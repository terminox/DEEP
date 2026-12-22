import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

// record.ts reaches env.ts through awardRules → pauseSchedule, and env.ts
// parses process.env at import. Nothing here touches the database.
process.env.JWT_SECRET ??= "test-secret";
process.env.DATABASE_URL ??= "postgresql://test@localhost:5432/test";
const { buildPassport, localDay, resolveTimeZone, causeLabel, passportSnapshotSchema, servePassport, cleanHolderName } =
  await import("../src/lib/passport/record.js");
const { contentHash, CODE_LENGTH } = await import("../src/lib/passport/code.js");
const { generateCode, normalizeCode, displayCode } = await import("../src/lib/shortCode.js");
type PassportSource = import("../src/lib/passport/record.js").PassportSource;
type LedgerAward = import("../src/lib/passport/record.js").LedgerAward;

const OAK = {
  id: "oak",
  name: "Oak",
  tagline: "Steady & Strong",
  palette: "mist",
  stages: [
    // Deliberately out of displayOrder.
    { id: "oak-3", name: "Mature Oak", displayOrder: 2, sunlightRequired: 700, artPath: "/media/garden/images/oak-3.png" },
    { id: "oak-1", name: "Oak Seedling", displayOrder: 0, sunlightRequired: 0, artPath: "/media/garden/images/oak-1.png" },
    { id: "oak-2", name: "Young Oak", displayOrder: 1, sunlightRequired: 200, artPath: null },
  ],
};
const SAKURA = {
  id: "sakura",
  name: "Sakura",
  tagline: "Gentle Bloom",
  palette: "blush",
  stages: [
    { id: "sak-1", name: "Bud", displayOrder: 0, sunlightRequired: 0, artPath: null },
    { id: "sak-2", name: "Blossom", displayOrder: 1, sunlightRequired: 10, artPath: null },
  ],
};

let seq = 0;
function award(at: string, sunlight: number, over: Partial<LedgerAward> = {}): LedgerAward {
  seq += 1;
  return {
    id: `a${String(seq).padStart(4, "0")}`,
    kind: "SESSION_COMPLETED",
    plantId: "oak",
    sunlight,
    dayKey: at.slice(0, 10),
    timezone: "Asia/Bangkok",
    createdAt: new Date(at),
    ...over,
  };
}

function source(over: Partial<PassportSource> = {}): PassportSource {
  return {
    locale: "en",
    timezone: "Asia/Bangkok",
    holderName: "Mali Srisuk",
    memberSince: new Date("2026-04-11T20:00:00Z"),
    selectedPlantId: "oak",
    plants: [OAK, SAKURA],
    progress: [],
    awards: [],
    sessions: [],
    gifts: [],
    peaceMessages: { count: 0, firstAt: null },
    ...over,
  };
}

const oakOf = (s: PassportSource) => buildPassport(s).plants.find((p) => p.plantId === "oak")!;
const stageDays = (s: PassportSource) => oakOf(s).stages.map((st) => [st.reached, st.reachedOn]);

test("an empty history is a valid record with zeros, nulls and empty lists", () => {
  const record = buildPassport(source({ selectedPlantId: null }));
  assert.deepEqual(record, {
    schemaVersion: 1,
    locale: "en",
    timezone: "Asia/Bangkok",
    holder: { name: "Mali Srisuk", memberSince: "2026-04-12" },
    plants: [],
    practice: { sessions: 0, minutes: 0, practiceDays: 0, firstSessionOn: null },
    pause: { attended: 0, firstOn: null },
    compassion: [],
    peaceMessages: { count: 0, firstOn: null },
  });
  assert.deepEqual(passportSnapshotSchema.parse(record), record);
});

test("the selected plant at 0 sunlight shows its first stage reached and undated", () => {
  const oak = oakOf(source());
  assert.equal(oak.sunlight, 0);
  assert.equal(oak.nextThreshold, 200);
  assert.deepEqual(
    oak.stages.map((s) => [s.index, s.name, s.reached, s.reachedOn]),
    [
      [0, "Oak Seedling", true, null],
      [1, "Young Oak", false, null],
      [2, "Mature Oak", false, null],
    ],
  );
});

test("stages are dated by replaying an unsorted ledger in createdAt order", () => {
  const awards = [
    award("2026-07-03T05:00:00Z", 100), // lifts 150 → 250, crosses 200
    award("2026-04-12T05:00:00Z", 50), // first credit
    award("2026-05-01T05:00:00Z", 100),
  ];
  assert.deepEqual(stageDays(source({ awards, progress: [{ plantId: "oak", sunlight: 250 }] })), [
    [true, "2026-04-12"],
    [true, "2026-07-03"],
    [false, null],
  ]);
});

test("one award crossing two thresholds dates both stages on its day", () => {
  const awards = [award("2026-04-12T05:00:00Z", 5), award("2026-06-01T05:00:00Z", 800)];
  assert.deepEqual(stageDays(source({ awards, progress: [{ plantId: "oak", sunlight: 805 }] })), [
    [true, "2026-04-12"],
    [true, "2026-06-01"],
    [true, "2026-06-01"],
  ]);
  assert.equal(oakOf(source({ awards, progress: [{ plantId: "oak", sunlight: 805 }] })).nextThreshold, null);
});

test("ties on createdAt are broken by id", () => {
  // Same instant, each big enough to cross 200 alone, in zones on different
  // days. The lower id is replayed first, whatever the input order.
  const at = "2026-04-12T16:30:00Z"; // 23:30 in Bangkok, 01:30 next day in Tokyo
  const awards = [
    award(at, 250, { id: "b", timezone: "Asia/Bangkok" }),
    award(at, 250, { id: "a", timezone: "Asia/Tokyo" }),
  ];
  const days = stageDays(source({ awards, progress: [{ plantId: "oak", sunlight: 500 }] }));
  assert.deepEqual(days[1], [true, "2026-04-13"]);
});

test("each stage date uses the zone of the award that reached it", () => {
  const awards = [award("2026-04-12T20:00:00Z", 250, { timezone: "America/New_York" })];
  assert.deepEqual(stageDays(source({ awards, progress: [{ plantId: "oak", sunlight: 250 }] }))[1], [
    true,
    "2026-04-12",
  ]);
  const tokyo = [award("2026-04-12T20:00:00Z", 250, { timezone: "Asia/Tokyo" })];
  assert.deepEqual(stageDays(source({ awards: tokyo, progress: [{ plantId: "oak", sunlight: 250 }] }))[1], [
    true,
    "2026-04-13",
  ]);
});

test("a ledger shorter than progress leaves a reached stage undated", () => {
  const awards = [award("2026-04-12T05:00:00Z", 50)];
  assert.deepEqual(stageDays(source({ awards, progress: [{ plantId: "oak", sunlight: 300 }] })), [
    [true, "2026-04-12"],
    [true, null],
    [false, null],
  ]);
});

test("a threshold raised above current sunlight is not reached, even if the ledger passed it", () => {
  const raised = { ...OAK, stages: OAK.stages.map((s) => (s.displayOrder === 1 ? { ...s, sunlightRequired: 400 } : s)) };
  const awards = [award("2026-04-12T05:00:00Z", 450)];
  const oak = oakOf(source({ plants: [raised], awards, progress: [{ plantId: "oak", sunlight: 300 }] }));
  assert.deepEqual(
    oak.stages.map((s) => [s.reached, s.reachedOn]),
    [
      [true, "2026-04-12"],
      [false, null],
      [false, null],
    ],
  );
  assert.equal(oak.nextThreshold, 400);
});

test("a plant with no stages is listed with empty stages and no next threshold", () => {
  const bare = { ...OAK, stages: [] };
  const oak = oakOf(source({ plants: [bare], progress: [{ plantId: "oak", sunlight: 30 }] }));
  assert.deepEqual(oak.stages, []);
  assert.equal(oak.nextThreshold, null);
});

test("awards with a null or foreign plantId never date a stage", () => {
  const awards = [
    award("2026-04-01T05:00:00Z", 500, { plantId: null }),
    award("2026-04-02T05:00:00Z", 500, { plantId: "deleted-plant" }),
    award("2026-04-12T05:00:00Z", 10),
  ];
  const record = buildPassport(source({ awards, progress: [{ plantId: "oak", sunlight: 10 }] }));
  assert.deepEqual(record.plants.map((p) => p.plantId), ["oak"]);
  assert.deepEqual(record.plants[0]!.stages[0]!.reachedOn, "2026-04-12");
});

test("every grown plant is listed: selected first, the rest by first credit", () => {
  const record = buildPassport(
    source({
      selectedPlantId: "sakura",
      plants: [OAK, SAKURA, { ...SAKURA, id: "lotus" }, { ...SAKURA, id: "orange" }],
      progress: [
        { plantId: "oak", sunlight: 5 },
        { plantId: "lotus", sunlight: 7 },
        { plantId: "orange", sunlight: 0 }, // picked once, never grown
        { plantId: "gone", sunlight: 40 }, // catalog row deleted
      ],
      awards: [
        award("2026-06-01T05:00:00Z", 7, { plantId: "lotus" }),
        award("2026-05-01T05:00:00Z", 5, { plantId: "oak" }),
      ],
    }),
  );
  assert.deepEqual(
    record.plants.map((p) => [p.plantId, p.selected, p.sunlight]),
    [
      ["sakura", true, 0],
      ["oak", false, 5],
      ["lotus", false, 7],
    ],
  );
});

test("practice counts sessions, floors minutes and counts local days", () => {
  const record = buildPassport(
    source({
      sessions: [
        // 00:00:00 local in Bangkok is the new day, not the old one.
        { durationSeconds: 119, completedAt: new Date("2026-04-12T17:00:00Z") },
        { durationSeconds: 61, completedAt: new Date("2026-04-12T16:59:59Z") },
        { durationSeconds: 60, completedAt: new Date("2026-04-13T03:00:00Z") },
      ],
    }),
  );
  assert.deepEqual(record.practice, {
    sessions: 3,
    minutes: 4,
    practiceDays: 2,
    firstSessionOn: "2026-04-12",
  });
});

test("pause counts attended awards and dates the first by its pause date", () => {
  const record = buildPassport(
    source({
      awards: [
        award("2026-05-20T13:50:00Z", 5, { kind: "PAUSE_ATTENDED", dayKey: "2026-05-20" }),
        award("2026-04-15T13:50:00Z", 5, { kind: "PAUSE_ATTENDED", dayKey: "2026-04-15" }),
        award("2026-04-16T13:50:00Z", 1, { kind: "PEACE_MESSAGE" }),
      ],
    }),
  );
  assert.deepEqual(record.pause, { attended: 2, firstOn: "2026-04-15" });
});

test("compassion is labelled per locale, ordered by first gift then cause id", () => {
  const gifts = [
    { causeId: "nature", hearts: 3, firstAt: new Date("2026-05-01T03:00:00Z") },
    { causeId: "peace", hearts: 40, firstAt: new Date("2026-04-15T03:00:00Z") },
    { causeId: "mystery", hearts: 2, firstAt: new Date("2026-05-01T03:00:00Z") },
  ];
  const en = buildPassport(source({ gifts })).compassion;
  assert.deepEqual(en, [
    { causeId: "peace", label: "Peace & Well-being", hearts: 40, firstGivenOn: "2026-04-15" },
    { causeId: "mystery", label: "Other causes", hearts: 2, firstGivenOn: "2026-05-01" },
    { causeId: "nature", label: "Nature", hearts: 3, firstGivenOn: "2026-05-01" },
  ]);
  const th = buildPassport(source({ locale: "th", gifts })).compassion.map((c) => c.label);
  assert.deepEqual(th, ["สันติภาพและความเป็นอยู่ที่ดี", "ประเด็นอื่น ๆ", "ธรรมชาติ"]);
  assert.equal(causeLabel("toString", "en"), "Other causes");
  assert.equal(causeLabel("community", "th"), "ชุมชน");
});

test("peace messages carry the count and the first local day", () => {
  const record = buildPassport(
    source({ peaceMessages: { count: 2, firstAt: new Date("2026-05-10T17:30:00Z") } }),
  );
  assert.deepEqual(record.peaceMessages, { count: 2, firstOn: "2026-05-11" });
});

test("resolveTimeZone takes the first valid zone and falls back to Bangkok", () => {
  assert.equal(resolveTimeZone("Not/AZone", null, "Europe/Paris"), "Europe/Paris");
  assert.equal(resolveTimeZone("Not/AZone", "", undefined), "Asia/Bangkok");
  const awards = [award("2026-04-12T20:00:00Z", 5, { timezone: "Not/AZone" })];
  // An award with an unusable zone is dated in the record's zone instead.
  assert.equal(oakOf(source({ awards, progress: [{ plantId: "oak", sunlight: 5 }] })).stages[0]!.reachedOn, "2026-04-13");
});

test("localDay is Gregorian with Latin digits even under a Buddhist process locale", () => {
  const record = fileURLToPath(new URL("../src/lib/passport/record.ts", import.meta.url));
  const out = execFileSync(
    process.execPath,
    [
      "--import",
      "tsx",
      "--input-type=module",
      "-e",
      `const { localDay } = await import(${JSON.stringify(record)});
       const calendar = new Intl.DateTimeFormat().resolvedOptions().calendar;
       console.log(JSON.stringify({ calendar, day: localDay(new Date("2026-04-12T17:00:00Z"), "Asia/Bangkok") }));`,
    ],
    { env: { ...process.env, LC_ALL: "th_TH.UTF-8" }, encoding: "utf8" },
  );
  const { calendar, day } = JSON.parse(out.trim().split("\n").pop()!);
  assert.equal(calendar, "buddhist", "the child really runs under a Buddhist default calendar");
  assert.equal(day, "2026-04-13");
  assert.equal(localDay(new Date("2026-04-12T17:00:00Z"), "Asia/Bangkok"), "2026-04-13");
});

test("servePassport swaps every stage art path for its URL and nothing else", () => {
  const snapshot = buildPassport(source());
  const served = servePassport(snapshot, (path) => (path ? `https://api.test${path}` : null));
  assert.deepEqual(
    served.plants[0]!.stages.map((s) => s.artUrl),
    ["https://api.test/media/garden/images/oak-1.png", null, "https://api.test/media/garden/images/oak-3.png"],
  );
  assert.equal("artPath" in served.plants[0]!.stages[0]!, false);
  assert.deepEqual({ ...served, plants: [] }, { ...snapshot, plants: [] });
});

test("generated codes are 12 Crockford characters and normalize to themselves", () => {
  for (let i = 0; i < 200; i += 1) {
    const code = generateCode(CODE_LENGTH);
    assert.equal(code.length, CODE_LENGTH);
    assert.match(code, /^[0-9A-HJKMNP-TV-Z]{12}$/);
    assert.equal(normalizeCode(code, CODE_LENGTH), code);
    assert.equal(normalizeCode(displayCode(code), CODE_LENGTH), code);
  }
});

test("normalizeCode forgives case, hyphens, spaces and look-alikes, and rejects the rest", () => {
  assert.equal(normalizeCode("k7m2-q9xh-4tab", CODE_LENGTH), "K7M2Q9XH4TAB");
  assert.equal(normalizeCode(" K7M2 Q9XH 4TAB ", CODE_LENGTH), "K7M2Q9XH4TAB");
  assert.equal(normalizeCode("IL0O-0000-0000", CODE_LENGTH), "110000000000");
  assert.equal(normalizeCode("il00-0000-000o", CODE_LENGTH), "110000000000");
  assert.equal(normalizeCode("K7M2-Q9XH-4TA", CODE_LENGTH), null, "too short");
  assert.equal(normalizeCode("K7M2-Q9XH-4TABC", CODE_LENGTH), null, "too long");
  assert.equal(normalizeCode("K7M2-Q9XH-4TAU", CODE_LENGTH), null, "U is not Crockford");
  assert.equal(normalizeCode("K7M2_Q9XH_4TAB", CODE_LENGTH), null, "underscore");
  assert.equal(normalizeCode("../../etc/passw", CODE_LENGTH), null);
  assert.equal(normalizeCode("", CODE_LENGTH), null);
});

test("displayCode groups in fours", () => {
  assert.equal(displayCode("K7M2Q9XH4TAB"), "K7M2-Q9XH-4TAB");
});

test("contentHash ignores key order and sees every value", () => {
  const a = buildPassport(source({ gifts: [{ causeId: "peace", hearts: 1, firstAt: new Date("2026-04-15T03:00:00Z") }] }));
  const reordered = JSON.parse(JSON.stringify(a), (_key, value) =>
    value && typeof value === "object" && !Array.isArray(value)
      ? Object.fromEntries(Object.entries(value).reverse())
      : value,
  );
  assert.notEqual(JSON.stringify(reordered), JSON.stringify(a));
  assert.equal(contentHash(reordered), contentHash(a));
  assert.match(contentHash(a), /^[0-9a-f]{64}$/);
  assert.notEqual(contentHash({ ...a, holder: { ...a.holder, name: "Somchai" } }), contentHash(a));
  assert.notEqual(contentHash({ ...a, plants: [...a.plants].reverse(), compassion: [] }), contentHash(a));
});

test("stages sharing a displayOrder produce the same record whatever the input order", () => {
  const tied = [
    { id: "s-b", name: "Branch B", displayOrder: 1, sunlightRequired: 100, artPath: null },
    { id: "s-a", name: "Branch A", displayOrder: 1, sunlightRequired: 100, artPath: null },
    { id: "s-0", name: "Seed", displayOrder: 0, sunlightRequired: 0, artPath: null },
  ];
  const build = (stages: typeof tied) =>
    buildPassport(source({ plants: [{ ...OAK, stages }], progress: [{ plantId: "oak", sunlight: 150 }] }));
  const forward = build(tied);
  assert.deepEqual(build([...tied].reverse()), forward);
  assert.deepEqual(
    forward.plants[0]!.stages.map((s) => s.name),
    ["Seed", "Branch A", "Branch B"],
  );
  assert.equal(contentHash(build([...tied].reverse())), contentHash(forward));
});

test("cleanHolderName strips bidi overrides and zero-width characters, collapses whitespace", () => {
  assert.equal(cleanHolderName("Mali \u202Eevil\u202C"), "Mali evil");
  assert.equal(cleanHolderName("Ma\u200Dli"), "Mali");
  assert.equal(cleanHolderName("  Mali \t\n  Srisuk  "), "Mali Srisuk");
  assert.equal(cleanHolderName("\u202E\u200B\u200D \u0007"), null);
  assert.equal(cleanHolderName("x".repeat(61)), null);
  assert.equal(cleanHolderName("x".repeat(60)), "x".repeat(60));
});

test("cleanHolderName leaves a Thai name with combining vowels and tone marks intact", () => {
  const name = "สมชาย ใจดี ผู้เขียน\u0E48\u0E34";
  assert.match("\u0E34\u0E48", /^\p{Mn}+$/u);
  assert.doesNotMatch(name, /[\p{Cc}\p{Cf}]/u);
  assert.equal(cleanHolderName(name), name);
  assert.equal(cleanHolderName("น้ำใจ"), "น้ำใจ");
});
