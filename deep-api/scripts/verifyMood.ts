// End-to-end proof of the mood check-in: GET /me/moods and PUT /me/moods/:dayKey
// (create, idempotent update, note trimming/clearing, past days, the future
// guard in the caller's own timezone, validation, auth, isolation between
// members, and account deletion cascading to the rows).
//
// Drives the real HTTP routes with fastify inject() against a THROWAWAY
// database, and refuses to run against anything not named *_verify / *_test.
//
//   createdb deep_verify
//   DATABASE_URL="postgresql://.../deep_verify" npx prisma migrate deploy
//   DATABASE_URL="postgresql://.../deep_verify" npm run verify:mood
import assert from "node:assert/strict";
import crypto from "node:crypto";

const dbName = (process.env.DATABASE_URL ?? "").split("?")[0]?.split("/").pop() ?? "";
if (!/_(verify|test)$/.test(dbName)) {
  console.error(
    `Refusing to run against database "${dbName}": name must end in _verify or _test.`,
  );
  process.exit(1);
}

const { buildApp } = await import("../src/app.js");
const { prisma } = await import("../src/prisma.js");
const { userDayKey } = await import("../src/lib/clientDay.js");

const pass = (msg: string) => console.log(`  ok  ${msg}`);
const json = (res: { body: string }) => JSON.parse(res.body);

type Headers = Record<string, string>;
type Entry = { dayKey: string; tone: string; note: string | null; updatedAt: string };

/** The "YYYY-MM-DD" one calendar day after `dayKey`. */
function nextDay(dayKey: string): string {
  const d = new Date(`${dayKey}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + 1);
  return d.toISOString().slice(0, 10);
}

async function main() {
  const app = buildApp();
  await app.ready();
  const tag = crypto.randomBytes(4).toString("hex");

  const signup = async (name: string) => {
    const res = await app.inject({
      method: "POST",
      url: "/auth/signup",
      payload: {
        email: `${name}-${tag}@deep.test`,
        password: "password123",
        displayName: `${name}-${tag}`,
      },
    });
    assert.equal(res.statusCode, 200, `signup ${name}`);
    const body = json(res);
    return { id: body.user.id as string, token: body.accessToken as string };
  };
  const [alice, bob] = await Promise.all(["alice", "bob"].map(signup));
  const auth = (who: { token: string }, tz?: string): Headers => ({
    authorization: `Bearer ${who.token}`,
    ...(tz ? { "x-device-timezone": tz } : {}),
  });

  // Kiritimati (UTC+14) and Pago Pago (UTC-11) are 25 hours apart, so their
  // calendar days always differ: a day that is "today" in one is "tomorrow"
  // in the other, whatever the UTC date is.
  const AHEAD = "Pacific/Kiritimati";
  const BEHIND = "Pacific/Pago_Pago";
  const today = userDayKey(new Date(), BEHIND);
  const aheadToday = userDayKey(new Date(), AHEAD);
  assert.notEqual(today, aheadToday, "test zones must be on different days");

  const list = async (who: Headers) => {
    const res = await app.inject({ method: "GET", url: "/me/moods", headers: who });
    assert.equal(res.statusCode, 200);
    return json(res).entries as Entry[];
  };
  const put = (who: Headers, dayKey: string, payload: unknown) =>
    app.inject({ method: "PUT", url: `/me/moods/${dayKey}`, headers: who, payload: payload as object });
  const rowCount = (userId: string) => prisma.moodEntry.count({ where: { userId } });

  const a = auth(alice, BEHIND);
  const b = auth(bob, BEHIND);

  // ---- 1. Empty list ----
  assert.deepEqual(await list(a), []);
  pass("a new member has no entries");

  // ---- 2. Create ----
  let res = await put(a, today, { tone: "light", note: "slow morning" });
  assert.equal(res.statusCode, 200);
  let entry = json(res).entry as Entry;
  assert.deepEqual(
    { dayKey: entry.dayKey, tone: entry.tone, note: entry.note },
    { dayKey: today, tone: "light", note: "slow morning" },
  );
  assert.ok(!Number.isNaN(Date.parse(entry.updatedAt)));
  assert.deepEqual(Object.keys(entry).sort(), ["dayKey", "note", "tone", "updatedAt"]);
  assert.equal((await list(a)).length, 1);
  pass("PUT today creates an entry with the wire shape");

  // ---- 3. Same day again updates, still one row ----
  res = await put(a, today, { tone: "bright", note: "better by noon" });
  assert.equal(res.statusCode, 200);
  assert.equal(json(res).entry.tone, "bright");
  assert.equal(json(res).entry.note, "better by noon");
  assert.equal(await rowCount(alice.id), 1);
  pass("PUT the same day updates in place (one row)");

  res = await put(a, today, { tone: "bright", note: "better by noon" });
  assert.equal(res.statusCode, 200);
  assert.equal(await rowCount(alice.id), 1);
  pass("PUT is idempotent");

  // ---- 4. Note trimming and clearing ----
  res = await put(a, today, { tone: "steady", note: "  padded words \n" });
  assert.equal(json(res).entry.note, "padded words");
  res = await put(a, today, { tone: "steady", note: "   \n " });
  assert.equal(json(res).entry.note, null);
  res = await put(a, today, { tone: "steady", note: "words again" });
  res = await put(a, today, { tone: "steady", note: null });
  assert.equal(json(res).entry.note, null);
  res = await put(a, today, { tone: "steady", note: "words once more" });
  res = await put(a, today, { tone: "steady" });
  assert.equal(res.statusCode, 200);
  assert.equal(json(res).entry.note, null);
  assert.equal(json(res).entry.tone, "steady");
  assert.equal((await prisma.moodEntry.findFirstOrThrow({ where: { userId: alice.id } })).note, null);
  pass("note is trimmed; whitespace, null and an omitted note all clear it");

  const exact = "a".repeat(1000);
  res = await put(a, today, { tone: "steady", note: ` ${exact} ` });
  assert.equal(res.statusCode, 200);
  assert.equal(json(res).entry.note, exact);
  pass("a 1000-character note (after trimming) is accepted");

  // ---- 5. Past days, listed ascending ----
  const past = [
    ["2026-02-28", "heavy"],
    ["2024-02-29", "tender"],
    ["2025-12-31", "light"],
  ] as const;
  for (const [day, tone] of past) {
    res = await put(a, day, { tone });
    assert.equal(res.statusCode, 200, day);
  }
  const days = (await list(a)).map((e) => e.dayKey);
  assert.deepEqual(days, ["2024-02-29", "2025-12-31", "2026-02-28", today].sort());
  assert.deepEqual(days, [...days].sort());
  pass("past days (incl. a leap day) are accepted and listed ascending by dayKey");

  // ---- 6. The future is judged in the caller's timezone ----
  res = await put(a, aheadToday, { tone: "light" });
  assert.equal(res.statusCode, 422);
  assert.equal(json(res).error.code, "mood_day_in_future");
  res = await put(a, nextDay(today), { tone: "light" });
  assert.equal(res.statusCode, 422);
  assert.equal(json(res).error.code, "mood_day_in_future");
  res = await put(auth(alice, AHEAD), aheadToday, { tone: "light" });
  assert.equal(res.statusCode, 200, "today in the caller's own zone is never the future");
  res = await put(auth(alice, AHEAD), nextDay(aheadToday), { tone: "light" });
  assert.equal(res.statusCode, 422);
  assert.equal(json(res).error.code, "mood_day_in_future");
  assert.equal(await prisma.moodEntry.count({ where: { userId: alice.id, dayKey: nextDay(aheadToday) } }), 0);
  pass("tomorrow is 422 mood_day_in_future, measured in X-Device-Timezone");

  // ---- 7. Validation ----
  for (const bad of ["2026-02-30", "2026-13-01", "2026-1-9", "yesterday", "20261009", "0000-01-01"]) {
    res = await put(a, encodeURIComponent(bad), { tone: "light" });
    assert.equal(res.statusCode, 400, bad);
    assert.equal(json(res).error.code, "validation_error", bad);
  }
  for (const tone of ["sad", "Light", "", 3, null]) {
    res = await put(a, today, { tone });
    assert.equal(res.statusCode, 400, String(tone));
    assert.equal(json(res).error.code, "validation_error");
  }
  res = await put(a, today, { note: "no colour" });
  assert.equal(res.statusCode, 400);
  res = await put(a, today, { tone: "light", note: "a".repeat(1001) });
  assert.equal(res.statusCode, 400);
  assert.equal(json(res).error.code, "validation_error");
  res = await put(a, today, { tone: "light", note: 42 });
  assert.equal(res.statusCode, 400);
  const kept = (await list(a)).find((e) => e.dayKey === today)!;
  assert.equal(kept.tone, "steady", "a rejected PUT leaves the entry untouched");
  pass("malformed/impossible dayKey, bad tone, missing tone, 1001-char note all 400");

  // ---- 8. Auth ----
  res = await app.inject({ method: "GET", url: "/me/moods" });
  assert.equal(res.statusCode, 401);
  res = await app.inject({ method: "PUT", url: `/me/moods/${today}`, payload: { tone: "light" } });
  assert.equal(res.statusCode, 401);
  pass("unauthenticated GET and PUT are 401");

  // ---- 9. Members are isolated ----
  assert.deepEqual(await list(b), []);
  res = await put(b, today, { tone: "heavy", note: "bob only" });
  assert.equal(res.statusCode, 200);
  const bobs = await list(b);
  assert.equal(bobs.length, 1);
  assert.equal(bobs[0]!.note, "bob only");
  const alices = await list(a);
  assert.ok(alices.every((e) => e.note !== "bob only"));
  assert.equal(alices.find((e) => e.dayKey === today)!.tone, "steady");
  pass("a second member neither sees nor overwrites the first member's entries");

  // ---- 10. Account deletion cascades ----
  assert.ok((await rowCount(alice.id)) > 0);
  await prisma.user.delete({ where: { id: alice.id } });
  assert.equal(await rowCount(alice.id), 0);
  assert.equal(await rowCount(bob.id), 1);
  pass("deleting a user removes their entries and only theirs");

  await prisma.user.delete({ where: { id: bob.id } });
  await app.close();
  await prisma.$disconnect();
  console.log("\nverify:mood passed");
}

main().catch(async (err) => {
  console.error(err);
  await prisma.$disconnect();
  process.exit(1);
});
