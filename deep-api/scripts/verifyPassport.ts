// End-to-end proof of the Growth Passport: the live record, frozen issues, and
// the public verify route.
//
// Drives the real HTTP routes with fastify inject() against a THROWAWAY
// database, and refuses to run against anything not named *_verify / *_test.
// History rows are written straight to the tables so their instants and zones
// are exact; membership is flipped with the dev route (POST /dev/premium).
//
//   createdb deep_verify
//   DATABASE_URL="postgresql://.../deep_verify" npx prisma migrate deploy
//   DATABASE_URL="postgresql://.../deep_verify" npm run verify:passport
import assert from "node:assert/strict";
import crypto from "node:crypto";

const dbName = (process.env.DATABASE_URL ?? "").split("?")[0]?.split("/").pop() ?? "";
if (!/_(verify|test)$/.test(dbName)) {
  console.error(
    `Refusing to run against database "${dbName}": name must end in _verify or _test.`,
  );
  process.exit(1);
}

// env.ts parses process.env once at import, so configure before importing
// anything that reaches it. (Real env vars beat .env, which never overrides.)
process.env.ALLOW_DEV_ENTITLEMENT = "true";
delete process.env.PASSPORT_VERIFY_BASE_URL;

const { buildApp } = await import("../src/app.js");
const { prisma } = await import("../src/prisma.js");
const { generateCode } = await import("../src/lib/shortCode.js");
const { CODE_LENGTH } = await import("../src/lib/passport/code.js");

const pass = (msg: string) => console.log(`  ok  ${msg}`);
const json = (res: { body: string }) => JSON.parse(res.body);

type Stage = { index: number; name: string; reached: boolean; reachedOn: string | null; artUrl: string | null };
type Plant = { plantId: string; selected: boolean; sunlight: number; nextThreshold: number | null; stages: Stage[] };
type Passport = {
  schemaVersion: number;
  locale: string;
  timezone: string;
  holder: { name: string; memberSince: string };
  plants: Plant[];
  practice: { sessions: number; minutes: number; practiceDays: number; firstSessionOn: string | null };
  pause: { attended: number; firstOn: string | null };
  compassion: Array<{ causeId: string; label: string; hearts: number; firstGivenOn: string }>;
  peaceMessages: { count: number; firstOn: string | null };
};
type Issue = { code: string; displayCode: string; verifyUrl: string; issuedAt: string; passport: Passport };

async function main() {
  const app = buildApp();
  await app.ready();
  const tag = crypto.randomBytes(4).toString("hex");
  const oakId = `pv-oak-${tag}`;
  const sakuraId = `pv-sakura-${tag}`;

  await prisma.plant.create({
    data: {
      id: oakId,
      name: "Oak",
      tagline: "Steady & Strong",
      palette: "mist",
      stages: {
        create: [
          { name: "Oak Seedling", displayOrder: 0, sunlightRequired: 0, mascotPath: "/media/garden/images/oak-1.png" },
          { name: "Young Oak", displayOrder: 1, sunlightRequired: 200, mascotBgPath: "/media/garden/images/oak-2-bg.png" },
          { name: "Mature Oak", displayOrder: 2, sunlightRequired: 700 },
        ],
      },
    },
  });
  await prisma.plant.create({
    data: {
      id: sakuraId,
      name: "Sakura",
      tagline: "Gentle Bloom",
      palette: "blush",
      stages: { create: [{ name: "Sakura Bud", displayOrder: 0, sunlightRequired: 0 }] },
    },
  });

  const signup = async (name: string) => {
    const res = await app.inject({
      method: "POST",
      url: "/auth/signup",
      payload: { email: `${name}-${tag}@deep.test`, password: "password123", displayName: name },
    });
    assert.equal(res.statusCode, 200, `signup ${name}`);
    const body = json(res);
    return { id: body.user.id as string, headers: { authorization: `Bearer ${body.accessToken}` } };
  };
  const setPremium = async (userId: string, active: boolean) => {
    const res = await app.inject({ method: "POST", url: "/dev/premium", payload: { userId, active } });
    assert.equal(res.statusCode, 200, "dev premium flip");
  };
  const getPassport = (headers: Record<string, string>) =>
    app.inject({
      method: "GET",
      url: "/me/passport",
      headers: { ...headers, "x-device-timezone": "America/New_York" },
    });
  const issue = (headers: Record<string, string>, payload: object = {}) =>
    app.inject({ method: "POST", url: "/me/passport/issues", headers, payload });
  const verify = (code: string) => app.inject({ method: "GET", url: `/passport/verify/${code}` });

  const nora = await signup("nora");
  const mia = await signup("mia");
  await setPremium(mia.id, true);

  for (const res of [await getPassport(nora.headers), await issue(nora.headers)]) {
    assert.equal(res.statusCode, 403);
    assert.equal(json(res).error.code, "premium_locked");
  }
  assert.equal((await app.inject({ method: "GET", url: "/me/passport" })).statusCode, 401);
  pass("1. a non-member gets 403 premium_locked on both member routes; no token is 401");

  let res = await getPassport(mia.headers);
  assert.equal(res.statusCode, 200);
  assert.equal(res.headers["cache-control"], "no-store");
  const empty = json(res);
  assert.equal(empty.latestIssue, null);
  assert.deepEqual(
    { ...empty.passport, holder: { ...empty.passport.holder, memberSince: "x" } },
    {
      schemaVersion: 1,
      locale: "en",
      timezone: "America/New_York",
      holder: { name: "mia", memberSince: "x" },
      plants: [],
      practice: { sessions: 0, minutes: 0, practiceDays: 0, firstSessionOn: null },
      pause: { attended: 0, firstOn: null },
      compassion: [],
      peaceMessages: { count: 0, firstOn: null },
    },
  );
  assert.match(empty.passport.holder.memberSince, /^\d{4}-\d{2}-\d{2}$/);
  pass("2. a member with no history gets a valid empty record (zone from the request header)");

  // Mia's history, in Bangkok. Each instant sits where the local day matters.
  await prisma.user.update({
    where: { id: mia.id },
    data: { timezone: "Asia/Bangkok", selectedPlantId: oakId, createdAt: new Date("2026-04-11T18:00:00Z") },
  });
  await prisma.userPlantProgress.create({ data: { userId: mia.id, plantId: oakId, sunlight: 255 } });
  const grant = (kind: "SESSION_COMPLETED" | "PAUSE_ATTENDED", at: string, sunlight: number, dayKey: string, timezone = "Asia/Bangkok") =>
    prisma.award.create({
      data: { userId: mia.id, kind, dayKey, sourceId: crypto.randomUUID(), hearts: sunlight, sunlight, plantId: oakId, timezone, createdAt: new Date(at) },
    });
  await grant("SESSION_COMPLETED", "2026-07-03T17:30:00Z", 200, "2026-07-04"); // 00:30 Bangkok: crosses 200
  await grant("SESSION_COMPLETED", "2026-04-12T05:00:00Z", 50, "2026-04-12");
  await grant("PAUSE_ATTENDED", "2026-04-15T13:50:00Z", 5, "2026-04-15");
  await prisma.practiceSession.createMany({
    data: [
      { id: crypto.randomUUID(), userId: mia.id, title: "Calm", durationSeconds: 600, completedAt: new Date("2026-04-12T17:00:00Z") },
      { id: crypto.randomUUID(), userId: mia.id, title: "Calm", durationSeconds: 330, completedAt: new Date("2026-04-12T03:00:00Z") },
    ],
  });
  await prisma.heartSpend.createMany({
    data: [
      { id: crypto.randomUUID(), userId: mia.id, amount: 30, category: "peace", createdAt: new Date("2026-04-15T03:00:00Z") },
      { id: crypto.randomUUID(), userId: mia.id, amount: 10, category: "peace", createdAt: new Date("2026-06-01T03:00:00Z") },
      { id: crypto.randomUUID(), userId: mia.id, amount: 2, category: "mystery", createdAt: new Date("2026-05-01T18:00:00Z") },
    ],
  });
  await prisma.peaceMessage.createMany({
    data: [
      { userId: mia.id, displayName: "mia", text: "Peace to all", pauseDate: "2026-05-10", createdAt: new Date("2026-05-10T17:30:00Z") },
      { userId: mia.id, displayName: "mia", text: "Hidden one", pauseDate: "2026-04-20", status: "HIDDEN", createdAt: new Date("2026-04-20T13:55:00Z") },
    ],
  });

  res = await getPassport(mia.headers);
  assert.equal(res.statusCode, 200);
  let live: Passport = json(res).passport;
  assert.equal(live.timezone, "Asia/Bangkok", "User.timezone beats the request header");
  assert.equal(live.holder.memberSince, "2026-04-12");
  assert.equal(live.plants.length, 1);
  const oak = live.plants[0]!;
  assert.deepEqual(
    [oak.plantId, oak.selected, oak.sunlight, oak.nextThreshold],
    [oakId, true, 255, 700],
  );
  assert.deepEqual(
    oak.stages.map((s) => [s.index, s.name, s.reached, s.reachedOn]),
    [
      [0, "Oak Seedling", true, "2026-04-12"],
      [1, "Young Oak", true, "2026-07-04"],
      [2, "Mature Oak", false, null],
    ],
  );
  assert.match(oak.stages[0]!.artUrl!, /^https?:\/\/[^/]+\/media\/garden\/images\/oak-1\.png$/);
  assert.match(oak.stages[1]!.artUrl!, /oak-2-bg\.png$/, "falls back to the background art");
  assert.equal(oak.stages[2]!.artUrl, null);
  assert.deepEqual(live.practice, { sessions: 2, minutes: 15, practiceDays: 2, firstSessionOn: "2026-04-12" });
  assert.deepEqual(live.pause, { attended: 1, firstOn: "2026-04-15" });
  assert.deepEqual(live.compassion, [
    { causeId: "peace", label: "Peace & Well-being", hearts: 40, firstGivenOn: "2026-04-15" },
    { causeId: "mystery", label: "Other causes", hearts: 2, firstGivenOn: "2026-05-02" },
  ]);
  assert.deepEqual(live.peaceMessages, { count: 1, firstOn: "2026-05-11" });
  pass("3. awards, sessions, heart spends and peace messages show up on the right local days");

  const thai = json(await app.inject({ method: "GET", url: "/me/passport", headers: { ...mia.headers, "accept-language": "th" } }));
  assert.equal(thai.passport.locale, "th");
  assert.equal(thai.passport.compassion[0].label, "สันติภาพและความเป็นอยู่ที่ดี");
  pass("4. Accept-Language th yields a th record with Thai cause labels");

  res = await app.inject({ method: "PUT", url: "/me/garden/plant", headers: mia.headers, payload: { plantId: sakuraId } });
  assert.equal(res.statusCode, 200, "switch plant");
  live = json(await getPassport(mia.headers)).passport;
  assert.deepEqual(
    live.plants.map((p) => [p.plantId, p.selected, p.sunlight]),
    [
      [sakuraId, true, 0],
      [oakId, false, 255],
    ],
  );
  assert.equal(live.plants[1]!.stages[1]!.reachedOn, "2026-07-04");
  pass("5. switching plants keeps the old plant, with its dates, after the new selected one");

  res = await issue(mia.headers);
  assert.equal(res.statusCode, 201);
  const first: Issue = json(res).issue;
  assert.match(first.code, /^[0-9A-HJKMNP-TV-Z]{12}$/);
  assert.equal(first.displayCode, first.code.match(/.{4}/g)!.join("-"));
  assert.equal(first.verifyUrl, `https://deeppeace.space/verify/${first.displayCode}`);
  assert.ok(!Number.isNaN(Date.parse(first.issuedAt)));
  assert.deepEqual(first.passport, live);
  res = await issue(mia.headers);
  assert.equal(res.statusCode, 200);
  assert.deepEqual(json(res).issue, first);
  const latest = json(await getPassport(mia.headers)).latestIssue;
  assert.deepEqual(latest, { code: first.code, displayCode: first.displayCode, verifyUrl: first.verifyUrl, issuedAt: first.issuedAt });
  pass("6. issuing twice with no change returns the same code with 200; GET shows it as latestIssue");

  for (const holderName of ["", "   ", "x".repeat(61)]) {
    res = await issue(mia.headers, { holderName });
    assert.equal(res.statusCode, 400, `holderName ${JSON.stringify(holderName)}`);
    assert.equal(json(res).error.code, "validation_error");
  }
  res = await issue(mia.headers, { holderName: "  Mali Srisuk  " });
  assert.equal(res.statusCode, 201);
  const named: Issue = json(res).issue;
  assert.notEqual(named.code, first.code);
  assert.equal(named.passport.holder.name, "Mali Srisuk");
  await prisma.practiceSession.create({
    data: { id: crypto.randomUUID(), userId: mia.id, title: "Calm", durationSeconds: 120, completedAt: new Date("2026-08-01T03:00:00Z") },
  });
  res = await issue(mia.headers, { holderName: "Mali Srisuk" });
  assert.equal(res.statusCode, 201);
  const changed: Issue = json(res).issue;
  assert.notEqual(changed.code, named.code);
  assert.equal(changed.passport.practice.sessions, 3);
  pass("7. a new holder name or new history produces a new code with 201; bad names are 400");

  res = await verify(changed.displayCode.toLowerCase());
  assert.equal(res.statusCode, 200);
  assert.equal(res.headers["cache-control"], "no-store");
  assert.equal(res.headers["x-robots-tag"], "noindex");
  assert.deepEqual(json(res).issue, changed);
  await prisma.user.update({ where: { id: mia.id }, data: { displayName: "Renamed" } });
  await grant("SESSION_COMPLETED", "2026-09-01T03:00:00Z", 500, "2026-09-01");
  await setPremium(mia.id, false);
  assert.equal((await getPassport(mia.headers)).statusCode, 403, "lapsed member is locked out");
  res = await verify(changed.code);
  assert.equal(res.statusCode, 200);
  assert.deepEqual(json(res).issue, changed);
  assert.deepEqual(json(await verify(first.code)).issue, first);
  pass("8. the public route serves the frozen record after live data changes and premium is revoked");

  const malformed = await verify("not-a-code");
  let unknown = generateCode(CODE_LENGTH);
  while (unknown === first.code || unknown === named.code || unknown === changed.code) unknown = generateCode(CODE_LENGTH);
  const missing = await verify(unknown);
  assert.equal(malformed.statusCode, 404);
  assert.equal(missing.statusCode, 404);
  assert.equal(malformed.body, missing.body);
  assert.equal(json(missing).error.code, "passport_not_found");
  for (const res of [malformed, missing]) {
    assert.equal(res.headers["cache-control"], "no-store");
    assert.equal(res.headers["x-robots-tag"], "noindex");
  }
  const long = await verify("A".repeat(150));
  // Fastify's maxParamLength (100) answers an over-long segment with its own 414 before the handler runs.
  assert.ok(long.statusCode === 404 || long.statusCode === 414, `over-long code answered ${long.statusCode}`);
  assert.ok(!long.body.includes("holder") && !long.body.includes("passport\""), "no issue data in a 404 body");
  pass("9. a malformed and an unknown code both 404 passport_not_found, byte-identical, uncached and noindex");

  await setPremium(mia.id, true);
  const [twin1, twin2] = await Promise.all([
    issue(mia.headers, { holderName: "Mali twin" }),
    issue(mia.headers, { holderName: "Mali twin" }),
  ]);
  assert.deepEqual([twin1.statusCode, twin2.statusCode].sort(), [200, 201]);
  assert.equal(json(twin1).issue.code, json(twin2).issue.code);
  pass("10. a double-tapped export mints one code");

  const rio = await signup("rio");
  await setPremium(rio.id, true);
  const rioCodes: string[] = [];
  for (let i = 1; i <= 20; i += 1) {
    res = await issue(rio.headers, { holderName: `Rio ${i}` });
    assert.equal(res.statusCode, 201, `issue ${i}`);
    rioCodes.push(json(res).issue.code);
  }
  res = await issue(rio.headers, { holderName: "Rio 20" });
  assert.equal(res.statusCode, 200, "unchanged content is still served at the cap");
  res = await issue(rio.headers, { holderName: "Rio 21" });
  assert.equal(res.statusCode, 429);
  assert.equal(json(res).error.code, "rate_limited");
  await prisma.passportIssue.updateMany({
    where: { code: rioCodes[0] },
    data: { createdAt: new Date(Date.now() - 25 * 60 * 60 * 1000) },
  });
  res = await issue(rio.headers, { holderName: "Rio 21" });
  assert.equal(res.statusCode, 201, "the cap is a rolling 24 hours");
  rioCodes.push(json(res).issue.code);
  pass("11. the 21st new issue in 24 hours is 429 rate_limited, counted from the table");

  await prisma.user.delete({ where: { id: rio.id } });
  assert.equal(await prisma.passportIssue.count({ where: { userId: rio.id } }), 0);
  assert.equal((await verify(rioCodes[1]!)).statusCode, 404);
  pass("12. deleting the user removes their issues, and their codes stop verifying");

  console.log("\nAll Growth Passport checks passed.");
  await app.close();
  await prisma.$disconnect();
}

main().catch(async (e) => {
  console.error("\nFAILED:", e);
  await prisma.$disconnect();
  process.exit(1);
});
