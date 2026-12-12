// End-to-end proof of forgot password: POST /auth/password/forgot and
// POST /auth/password/reset (no account enumeration, the cooldown, five wrong
// guesses kill a code, a code works once, the old password and every old
// session stop working, the new password and the returned tokens work).
//
// Drives the real HTTP routes with fastify inject() against a THROWAWAY
// database, and refuses to run against anything not named *_verify / *_test.
// Mail goes to the in-process log mailer, which is where the code is read back.
//
//   createdb deep_verify
//   DATABASE_URL="postgresql://.../deep_verify" npx prisma migrate deploy
//   DATABASE_URL="postgresql://.../deep_verify" npm run verify:password-reset
import assert from "node:assert/strict";
import crypto from "node:crypto";

const dbName = (process.env.DATABASE_URL ?? "").split("?")[0]?.split("/").pop() ?? "";
if (!/_(verify|test)$/.test(dbName)) {
  console.error(
    `Refusing to run against database "${dbName}": name must end in _verify or _test.`,
  );
  process.exit(1);
}
delete process.env.RESEND_API_KEY;
process.env.MAIL_LOG_ONLY = "true";

const { buildApp } = await import("../src/app.js");
const { prisma } = await import("../src/prisma.js");
const { mailer, LogMailer } = await import("../src/lib/mailer.js");
const { forgotEmailCooldown, forgotIpCooldown } = await import("../src/routes/auth.js");

assert.ok(mailer instanceof LogMailer, "log mailer is active");
const outbox = mailer.outbox;

const pass = (msg: string) => console.log(`  ok  ${msg}`);
const json = (res: { body: string }) => JSON.parse(res.body);

async function main() {
  const app = buildApp();
  await app.ready();
  const tag = crypto.randomBytes(4).toString("hex");
  const email = `reset-${tag}@deep.test`;

  const post = (url: string, payload: object, headers: Record<string, string> = {}) =>
    app.inject({ method: "POST", url, payload, headers });
  const forgot = (address: string, headers?: Record<string, string>) => {
    forgotIpCooldown.reset();
    return post("/auth/password/forgot", { email: address }, headers);
  };
  const lastCode = () => {
    const match = outbox.at(-1)?.text.match(/^(\d{6})$/m);
    assert.ok(match, "an email with a code was sent");
    return match[1]!;
  };
  const wrong = (code: string) => String((Number(code) + 1) % 1_000_000).padStart(6, "0");

  const signup = await post("/auth/signup", {
    email,
    password: "old-password",
    displayName: `Reset ${tag}`,
  });
  assert.equal(signup.statusCode, 200);
  const oldSession = json(signup);

  // Unknown address: same answer, no email.
  const before = outbox.length;
  const unknown = await forgot(`nobody-${tag}@deep.test`);
  assert.equal(unknown.statusCode, 200);
  assert.deepEqual(json(unknown), { ok: true });
  assert.equal(outbox.length, before);
  pass("an unknown address answers ok and sends nothing");

  // Known address, mixed case, Thai.
  const sent = await forgot(email.toUpperCase(), { "accept-language": "th-TH" });
  assert.equal(sent.statusCode, 200);
  assert.equal(outbox.at(-1)?.to, email);
  assert.match(outbox.at(-1)!.subject, /รหัสผ่าน/);
  const firstCode = lastCode();
  pass("a known address gets a six-digit code in the asked-for language");

  const again = await forgot(email);
  assert.equal(again.statusCode, 429);
  assert.equal(json(again).error.code, "rate_limited");
  pass("a second request within a minute is rate limited");

  // A fresh code replaces the old one.
  forgotEmailCooldown.reset();
  await forgot(email);
  const code = lastCode();
  if (code !== firstCode) {
    const stale = await post("/auth/password/reset", {
      email,
      code: firstCode,
      password: "new-password",
    });
    assert.equal(stale.statusCode, 400);
    pass("a replaced code no longer works");
  }

  const badShape = await post("/auth/password/reset", { email, code: "12ab56", password: "new-password" });
  assert.equal(badShape.statusCode, 400);
  const short = await post("/auth/password/reset", { email, code, password: "short" });
  assert.equal(short.statusCode, 400);
  pass("a malformed code or a short password is refused");

  // Four wrong guesses leave the code alive; the right one then works. The
  // stale-code try above was checked against the live code, so it counts.
  const spent = code !== firstCode ? 1 : 0;
  for (let i = spent; i < 4; i++) {
    const res = await post("/auth/password/reset", { email, code: wrong(code), password: "new-password" });
    assert.equal(res.statusCode, 400);
    assert.equal(json(res).error.code, "invalid_reset_code");
  }
  pass("wrong guesses answer invalid_reset_code");

  const reset = await post("/auth/password/reset", { email, code, password: "new-password" });
  assert.equal(reset.statusCode, 200, reset.body);
  const fresh = json(reset);
  assert.equal(fresh.user.email, email);
  assert.ok(fresh.accessToken && fresh.refreshToken);
  pass("the right code resets the password and signs in");

  const reuse = await post("/auth/password/reset", { email, code, password: "third-password" });
  assert.equal(reuse.statusCode, 400);
  pass("a code works only once");

  const oldLogin = await post("/auth/login", { email, password: "old-password" });
  assert.equal(oldLogin.statusCode, 401);
  const newLogin = await post("/auth/login", { email, password: "new-password" });
  assert.equal(newLogin.statusCode, 200);
  pass("the old password fails and the new one works");

  const oldRefresh = await post("/auth/refresh", { refreshToken: oldSession.refreshToken });
  assert.equal(oldRefresh.statusCode, 401);
  const newRefresh = await post("/auth/refresh", { refreshToken: fresh.refreshToken });
  assert.equal(newRefresh.statusCode, 200);
  // Access tokens are stateless JWTs, exactly as after a logout: an old one
  // lives out its ACCESS_TOKEN_TTL_SECONDS, then can't be refreshed.
  pass("sessions from before the reset can't refresh; the new one can");

  // Five wrong guesses kill a code, even the right one after.
  forgotEmailCooldown.reset();
  await forgot(email);
  const doomed = lastCode();
  for (let i = 0; i < 5; i++) {
    await post("/auth/password/reset", { email, code: wrong(doomed), password: "another-password" });
  }
  const locked = await post("/auth/password/reset", { email, code: doomed, password: "another-password" });
  assert.equal(locked.statusCode, 400);
  pass("five wrong guesses kill the code");

  // Expired codes fail.
  forgotEmailCooldown.reset();
  await forgot(email);
  const late = lastCode();
  await prisma.passwordResetCode.updateMany({
    where: { user: { email }, consumedAt: null },
    data: { expiresAt: new Date(Date.now() - 1000) },
  });
  const expired = await post("/auth/password/reset", { email, code: late, password: "another-password" });
  assert.equal(expired.statusCode, 400);
  pass("an expired code fails");

  const unknownReset = await post("/auth/password/reset", {
    email: `nobody-${tag}@deep.test`,
    code: "123456",
    password: "another-password",
  });
  assert.equal(unknownReset.statusCode, 400);
  assert.equal(json(unknownReset).error.code, "invalid_reset_code");
  pass("an unknown address answers exactly like a wrong code");

  // Account deletion takes the codes with it.
  await app.inject({
    method: "DELETE",
    url: "/me",
    headers: { authorization: `Bearer ${json(newLogin).accessToken}` },
  });
  assert.equal(await prisma.passwordResetCode.count({ where: { user: { email } } }), 0);
  pass("deleting the account deletes its codes");

  await app.close();
  console.log("\nAll password reset checks passed.");
}

main()
  .catch((e) => {
    console.error(e);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
