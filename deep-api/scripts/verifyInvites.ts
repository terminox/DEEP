// End-to-end proof of Share & Invite: codes, accepting, the gift to both
// people, and what each can see.
//
// Drives the real HTTP routes with fastify inject() against a THROWAWAY
// database, and refuses to run against anything not named *_verify / *_test.
//
//   createdb deep_verify
//   DATABASE_URL="postgresql://.../deep_verify" npx prisma migrate deploy
//   DATABASE_URL="postgresql://.../deep_verify" npm run verify:invites
import assert from "node:assert/strict";
import crypto from "node:crypto";

const dbName = (process.env.DATABASE_URL ?? "").split("?")[0]?.split("/").pop() ?? "";
if (!/_(verify|test)$/.test(dbName)) {
  console.error(`Refusing to run against database "${dbName}": name must end in _verify or _test.`);
  process.exit(1);
}

const { buildApp } = await import("../src/app.js");
const { prisma } = await import("../src/prisma.js");
const { acceptCooldown } = await import("../src/routes/invites.js");
const { DAILY_HEARTS_CAP } = await import("../src/lib/awardRules.js");
const { settleInvitations } = await import("../src/lib/invites.js");
const { userDayKey } = await import("../src/lib/clientDay.js");

const DAY_MS = 24 * 60 * 60 * 1000;
const TZ = "Asia/Bangkok";
const pass = (msg: string) => console.log(`  ok  ${msg}`);

const app = buildApp();
await app.ready();
const tag = crypto.randomBytes(4).toString("hex");
let seq = 0;

interface Member {
  id: string;
  name: string;
  token: string;
}

async function call(method: "GET" | "POST" | "DELETE", url: string, token?: string, payload?: object) {
  const res = await app.inject({
    method,
    url,
    headers: { "x-device-timezone": TZ, ...(token ? { authorization: `Bearer ${token}` } : {}) },
    ...(payload ? { payload } : {}),
  });
  return { status: res.statusCode, body: JSON.parse(res.body) };
}

async function join(name: string, daysAgo = 0): Promise<Member> {
  seq += 1;
  const { status, body } = await call("POST", "/auth/signup", undefined, {
    email: `inv-${tag}-${seq}@deep.test`,
    password: "password1",
    displayName: name,
  });
  assert.equal(status, 200, JSON.stringify(body));
  if (daysAgo > 0) {
    await prisma.user.update({
      where: { id: body.user.id },
      data: { createdAt: new Date(Date.now() - daysAgo * DAY_MS) },
    });
  }
  return { id: body.user.id, name, token: body.accessToken };
}

const friends = async (m: Member) => (await call("GET", "/me/friends", m.token)).body;
const accept = (m: Member, code: string) => {
  acceptCooldown.reset(m.id);
  return call("POST", "/me/invite/accept", m.token, { code });
};
const practise = (m: Member, id: string = crypto.randomUUID()) =>
  call("POST", "/me/practice/sessions", m.token, {
    sessions: [{ id, title: "Balancing Breath", durationSeconds: 60, completedAt: new Date().toISOString() }],
  });
const hearts = async (m: Member) =>
  (await prisma.userWallet.findUnique({ where: { userId: m.id } }))?.heartsBalance ?? 0;
const gifts = (m: Member) =>
  prisma.award.count({ where: { userId: m.id, kind: { in: ["INVITE_JOINED", "INVITE_ACCEPTED"] } } });
const setSwitch = (inviteHearts: boolean) =>
  prisma.remoteConfig.upsert({ where: { id: 1 }, update: { inviteHearts }, create: { id: 1, inviteHearts } });
const invitationOf = (m: Member) => prisma.invitation.findUnique({ where: { inviteeId: m.id } });

try {
  assert.equal((await call("GET", "/me/friends")).status, 401);

  // ---- codes
  const mali = await join("Mali", 30);
  const [one, two] = await Promise.all([friends(mali), friends(mali)]);
  assert.match(one.code, /^[0-9A-HJKMNP-TV-Z]{8}$/);
  assert.equal(one.code, two.code);
  assert.equal(one.giftHearts, 5);
  assert.equal(one.canAcceptInvite, false, "a 30 day old account is past the window");
  assert.equal((await call("GET", "/onboarding/config")).body.inviteHearts, true);
  pass("a member has one stable code, even when first asked for twice at once");

  // ---- accepting
  const nok = await join("Nok");
  assert.equal((await friends(nok)).canAcceptInvite, true);
  assert.equal((await accept(nok, "ZZZZ-ZZZZ")).body.error.code, "invite_not_found");
  assert.equal((await accept(nok, "nonsense!")).body.error.code, "invite_not_found");
  assert.equal((await accept(nok, (await friends(nok)).code)).body.error.code, "own_invite");
  assert.equal((await call("POST", "/me/invite/accept", nok.token, { code: "ZZZZZZZZ" })).status, 429);
  const typed = `${one.code.slice(0, 4)}-${one.code.slice(4)}`.toLowerCase();
  const accepted = await accept(nok, typed);
  assert.equal(accepted.status, 200, JSON.stringify(accepted.body));
  assert.equal(accepted.body.invitedBy.displayName, "Mali");
  assert.equal(accepted.body.canAcceptInvite, false);
  const again = await accept(nok, one.code);
  assert.equal(again.body.invitedBy.id, accepted.body.invitedBy.id);
  pass("a typed code is accepted once, and accepting it again changes nothing");

  const seen = await friends(mali);
  assert.deepEqual(seen.friends.map((f: object) => Object.keys(f).sort()), [["displayName", "id", "joinedAt"]]);
  assert.equal(seen.friends[0].displayName, "Nok");
  assert.ok(!JSON.stringify(seen).includes(nok.id), "a member id never reaches the other person");
  pass("the inviter sees a name and a join date, nothing else");

  // ---- refusals
  const other = await join("Other", 20);
  const otherCode = (await friends(other)).code;
  assert.equal((await accept(nok, otherCode)).body.error.code, "already_invited");
  assert.equal((await accept(mali, (await friends(nok)).code)).body.error.code, "invite_not_eligible");
  const settledIn = await join("Settled", 8);
  assert.equal((await accept(settledIn, otherCode)).body.error.code, "invite_not_eligible");
  const blocker = await join("Blocker");
  await prisma.userBlock.create({ data: { blockerId: other.id, blockedId: blocker.id } });
  assert.equal((await accept(blocker, otherCode)).body.error.code, "invite_not_found");
  const wary = await join("Wary");
  await prisma.userBlock.create({ data: { blockerId: wary.id, blockedId: other.id } });
  assert.equal((await accept(wary, otherCode)).body.error.code, "invite_not_found");
  await prisma.user.update({ where: { id: other.id }, data: { suspendedAt: new Date() } });
  assert.equal((await accept(await join("Late"), otherCode)).body.error.code, "invite_not_found");
  assert.equal((await accept(settledIn, otherCode)).body.error.code, "invite_not_eligible");
  await prisma.user.update({ where: { id: other.id }, data: { suspendedAt: null } });
  pass("a second inviter, an older account, a blocked pair and a suspended inviter are refused");

  const racer = await join("Racer");
  acceptCooldown.reset();
  const { acceptInvite } = await import("../src/lib/invites.js");
  const race = await Promise.allSettled(
    [one.code, otherCode, one.code, otherCode].map((code) => acceptInvite(racer.id, code)),
  );
  const winners = new Set(race.flatMap((r) => (r.status === "fulfilled" ? [r.value.inviterId] : [])));
  assert.equal(winners.size, 1, "one inviter wins");
  assert.equal(await prisma.invitation.count({ where: { inviteeId: racer.id } }), 1);
  pass("two invites accepted at once leave exactly one inviter");

  // ---- the gift
  assert.equal(await hearts(mali), 0, "joining alone pays nothing");
  const sessionId = crypto.randomUUID();
  const first = await practise(nok, sessionId);
  assert.equal(first.body.wallet.heartsBalance, 6, "1 for the session and 5 for the invite, in the same response");
  assert.equal(await hearts(mali), 5);
  assert.equal((await friends(mali)).heartsReceived, 5);
  await Promise.all([practise(nok, sessionId), practise(nok), settleInvitations(nok.id), settleInvitations(mali.id)]);
  assert.equal(await hearts(mali), 5);
  assert.deepEqual([await gifts(nok), await gifts(mali)], [1, 1]);
  assert.ok((await invitationOf(nok))?.settledAt);
  pass("the first practice gives both people 5 hearts, once, and replays add nothing");

  const sprinter = await join("Sprinter");
  await accept(sprinter, one.code);
  await Promise.all(Array.from({ length: 4 }, () => practise(sprinter)));
  await Promise.all([settleInvitations(sprinter.id), settleInvitations(mali.id)]);
  assert.deepEqual([await gifts(sprinter), await gifts(mali), await hearts(mali)], [1, 2, 10]);
  assert.ok((await invitationOf(sprinter))?.settledAt);
  pass("first practices that arrive together still pay each person once");

  // ---- a full day
  const ploy = await join("Ploy", 25);
  const ployCode = (await friends(ploy)).code;
  const today = userDayKey(new Date(), TZ);
  await prisma.user.update({ where: { id: ploy.id }, data: { timezone: TZ } });
  await prisma.dailyEarnTally.create({
    data: { userId: ploy.id, dayKey: today, hearts: DAILY_HEARTS_CAP - 1, sunlight: 0 },
  });
  const fah = await join("Fah", 2);
  await accept(fah, ployCode);
  await practise(fah);
  assert.deepEqual([await gifts(fah), await gifts(ploy)], [1, 0]);
  assert.equal((await invitationOf(fah))?.settledAt, null);
  await prisma.dailyEarnTally.update({
    where: { userId_dayKey: { userId: ploy.id, dayKey: today } },
    data: { hearts: 0 },
  });
  assert.equal((await friends(ploy)).heartsReceived, 5);
  assert.deepEqual([await gifts(fah), await gifts(ploy)], [1, 1]);
  const signUpDay = userDayKey(new Date(Date.now() - 2 * DAY_MS), TZ);
  const paid = await prisma.award.findMany({ where: { sourceId: fah.id }, select: { dayKey: true } });
  assert.deepEqual(paid.map((a) => a.dayKey), [signUpDay, signUpDay], "a retry on any day meets the same ledger key");
  pass("a gift stopped by the daily cap is paid later, and only to the person still owed");

  // ---- many friends in one day
  const crowd = await Promise.all(Array.from({ length: 6 }, (_, i) => join(`Friend ${i}`)));
  const host = await join("Host", 25);
  const hostCode = (await friends(host)).code;
  for (const m of crowd) {
    assert.equal((await accept(m, hostCode)).status, 200);
    await practise(m);
  }
  assert.equal(await gifts(host), 5);
  assert.equal((await friends(host)).friends.length, 6);
  assert.equal(await prisma.invitation.count({ where: { inviterId: host.id, settledAt: null } }), 0);
  pass("a member is thanked for at most 5 friends who joined on one day, and still sees them all");

  // ---- welcomed and thanked on the same day
  const both = await join("Both");
  await accept(both, otherCode);
  const bothCode = (await friends(both)).code;
  const theirs = await Promise.all(Array.from({ length: 5 }, (_, i) => join(`Theirs ${i}`)));
  for (const m of theirs) {
    assert.equal((await accept(m, bothCode)).status, 200);
    await practise(m);
  }
  await practise(both);
  // Six gifts and a session pass the day's cap, so the last one waits for room.
  await prisma.dailyEarnTally.updateMany({ where: { userId: both.id }, data: { hearts: 0 } });
  assert.equal((await friends(both)).heartsReceived, 30);
  pass("a member's own welcome never uses up a friend they can be thanked for");

  // ---- practice before accepting
  const early = await join("Early");
  await practise(early);
  await accept(early, otherCode);
  assert.deepEqual([await gifts(early), await gifts(other)], [1, 2]);
  pass("practising before accepting still counts");

  // ---- a settle that never ran
  const lost = await join("Lost");
  await accept(lost, otherCode);
  await prisma.award.create({
    data: { userId: lost.id, kind: "SESSION_COMPLETED", dayKey: today, sourceId: "lost", hearts: 1, sunlight: 1, timezone: TZ },
  });
  await friends(other);
  assert.deepEqual([await gifts(lost), await gifts(other)], [1, 3]);
  pass("the inviter opening their friends finishes a gift the practice couldn't");

  // ---- switched off
  const owed = await join("Owed", 25);
  await prisma.user.update({ where: { id: owed.id }, data: { timezone: TZ } });
  await prisma.dailyEarnTally.create({ data: { userId: owed.id, dayKey: today, hearts: DAILY_HEARTS_CAP } });
  const debtor = await join("Debtor");
  await accept(debtor, (await friends(owed)).code);
  await practise(debtor);
  assert.equal(await gifts(owed), 0);

  await setSwitch(false);
  const quiet = await join("Quiet");
  await accept(quiet, otherCode);
  await practise(quiet);
  assert.equal((await friends(quiet)).giftHearts, 0);
  assert.equal((await call("GET", "/onboarding/config")).body.inviteHearts, false);
  await friends(owed);
  assert.equal((await invitationOf(debtor))?.settledAt, null, "still owed while the day is full");
  await prisma.dailyEarnTally.update({
    where: { userId_dayKey: { userId: owed.id, dayKey: today } },
    data: { hearts: 0 },
  });
  assert.equal((await friends(owed)).heartsReceived, 5);
  pass("switching off never takes back a gift already owed");

  await setSwitch(true);
  await practise(quiet);
  assert.equal(await gifts(quiet), 0);
  pass("a first practice with the switch off gives nothing, then or after it returns");

  // ---- removing, blocking
  const connection = (await friends(nok)).invitedBy.id;
  const stranger = await join("Stranger");
  await call("DELETE", `/me/friends/${connection}`, stranger.token);
  assert.ok((await friends(nok)).invitedBy, "someone else's id does nothing");
  await call("DELETE", `/me/friends/${connection}`, nok.token);
  assert.equal((await friends(nok)).invitedBy, null);
  assert.ok(!(await friends(mali)).friends.some((f: { id: string }) => f.id === connection));
  assert.equal((await friends(nok)).canAcceptInvite, false);
  assert.equal((await accept(nok, one.code)).body.error.code, "already_invited");
  pass("removing a friend hides both people from each other, for good");

  await prisma.userBlock.create({ data: { blockerId: fah.id, blockedId: ploy.id } });
  assert.equal((await friends(ploy)).friends.length, 0);
  assert.equal((await friends(fah)).invitedBy, null);
  assert.equal((await accept(fah, ployCode)).body.error.code, "already_invited");
  pass("a block hides the connection from both people");

  // ---- admin
  const admin = await join("Admin");
  await prisma.user.update({ where: { id: admin.id }, data: { role: "ADMIN" } });
  const adminToken = (
    await call("POST", "/admin/auth/login", undefined, { email: `inv-${tag}-${seq}@deep.test`, password: "password1" })
  ).body.accessToken;
  const { stats } = (await call("GET", "/admin/invites/stats", adminToken)).body;
  assert.equal(stats.joined, await prisma.invitation.count());
  assert.equal(stats.practised, await prisma.invitation.count({ where: { practisedAt: { not: null } } }));
  assert.ok(stats.practised < stats.joined, "Racer joined and never practised");
  const { invites } = (await call("GET", `/admin/users/${nok.id}/invites`, adminToken)).body;
  assert.equal(invites.invitedBy.displayName, "Mali");
  const hosted = (await call("GET", `/admin/users/${host.id}/invites`, adminToken)).body.invites;
  assert.deepEqual([hosted.invitedBy, hosted.joined, hosted.practised], [null, 6, 6]);
  assert.equal((await call("GET", "/admin/invites/stats", nok.token)).status, 403);
  pass("admin counts joined and practised, per member and in total");

  // ---- deletion
  await call("DELETE", "/me", crowd[0]!.token);
  assert.equal((await friends(host)).friends.length, 5);
  assert.equal(await gifts(host), 5);
  await call("DELETE", "/me", host.token);
  assert.equal(await prisma.invitation.count({ where: { inviterId: host.id } }), 0);
  const orphan = await friends(crowd[1]!);
  assert.deepEqual([orphan.invitedBy, orphan.canAcceptInvite], [null, false]);
  assert.equal((await accept(crowd[1]!, otherCode)).body.error.code, "already_invited");
  pass("deleting either account removes the connection, and an account is still invited only once");

  console.log("\nShare & Invite verified.");
} finally {
  await app.close();
  await prisma.$disconnect();
}
