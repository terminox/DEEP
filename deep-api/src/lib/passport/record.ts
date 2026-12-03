// The Growth Passport record: its one declared shape, and the pure builder
// that derives it from a member's ledgers. No Prisma, no Fastify — the loader
// (load.ts) reads rows and hands them here.
//
// Stage dates are derived, never stored: no table records when a stage was
// reached, so the award ledger is replayed per plant and the award that first
// lifts the running sunlight total over a stage's current threshold dates it.
// Whether a stage is reached still comes from UserPlantProgress, through the
// same deriveStageIndex the garden uses; the ledger only supplies dates.
import { z } from "zod";
import { deriveStageIndex, isValidTimeZone } from "../awardRules.js";

const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const count = z.number().int().nonnegative();

const stageSchema = z.object({
  index: count,
  name: z.string(),
  sunlightRequired: z.number().int(),
  reached: z.boolean(),
  reachedOn: day.nullable(),
  // A media path, not a URL: resolved per request so a stored issue never pins
  // the host it was exported on.
  artPath: z.string().nullable(),
});

const plantSchema = z.object({
  plantId: z.string(),
  name: z.string(),
  tagline: z.string(),
  palette: z.string(),
  selected: z.boolean(),
  sunlight: count,
  nextThreshold: z.number().int().nullable(),
  stages: z.array(stageSchema),
});

export const PASSPORT_LOCALES = ["en", "th"] as const;
export type PassportLocale = (typeof PASSPORT_LOCALES)[number];

/** The stored snapshot. The single declaration every other shape derives from. */
export const passportSnapshotSchema = z.object({
  schemaVersion: z.literal(1),
  locale: z.enum(PASSPORT_LOCALES),
  timezone: z.string(),
  holder: z.object({ name: z.string(), memberSince: day }),
  plants: z.array(plantSchema),
  practice: z.object({
    sessions: count,
    minutes: count,
    practiceDays: count,
    firstSessionOn: day.nullable(),
  }),
  pause: z.object({ attended: count, firstOn: day.nullable() }),
  compassion: z.array(
    z.object({ causeId: z.string(), label: z.string(), hearts: z.number().int(), firstGivenOn: day }),
  ),
  peaceMessages: z.object({ count, firstOn: day.nullable() }),
});

export type PassportSnapshot = z.infer<typeof passportSnapshotSchema>;
type SnapshotPlant = PassportSnapshot["plants"][number];
type SnapshotStage = SnapshotPlant["stages"][number];

/** The record as served: identical to the snapshot except stage art is a URL. */
export type PassportStage = Omit<SnapshotStage, "artPath"> & { artUrl: string | null };
export type PassportPlant = Omit<SnapshotPlant, "stages"> & { stages: PassportStage[] };
export type PassportRecord = Omit<PassportSnapshot, "plants"> & { plants: PassportPlant[] };

export function servePassport(
  snapshot: PassportSnapshot,
  artUrl: (path: string | null) => string | null,
): PassportRecord {
  return {
    ...snapshot,
    plants: snapshot.plants.map((plant) => ({
      ...plant,
      stages: plant.stages.map(({ artPath, ...stage }) => ({ ...stage, artUrl: artUrl(artPath) })),
    })),
  };
}

// ---- Days -------------------------------------------------------------------

export const FALLBACK_TIMEZONE = "Asia/Bangkok";

/** The first valid IANA zone among the candidates, else Asia/Bangkok. */
export function resolveTimeZone(...candidates: Array<string | null | undefined>): string {
  for (const candidate of candidates) {
    if (candidate && isValidTimeZone(candidate)) return candidate;
  }
  return FALLBACK_TIMEZONE;
}

const dayFormatters = new Map<string, Intl.DateTimeFormat>();

/**
 * The Gregorian "YYYY-MM-DD" day `instant` falls on in `timeZone`. The calendar
 * and digits are pinned in the locale tag, so a Thai process locale (Buddhist
 * calendar) or Arabic digits can never leak into a day key.
 */
export function localDay(instant: Date, timeZone: string): string {
  let formatter = dayFormatters.get(timeZone);
  if (!formatter) {
    formatter = new Intl.DateTimeFormat("en-US-u-ca-gregory-nu-latn", {
      timeZone,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    });
    dayFormatters.set(timeZone, formatter);
  }
  let year = "";
  let month = "";
  let dayOfMonth = "";
  for (const { type, value } of formatter.formatToParts(instant)) {
    if (type === "year") year = value;
    else if (type === "month") month = value;
    else if (type === "day") dayOfMonth = value;
  }
  return `${year.padStart(4, "0")}-${month}-${dayOfMonth}`;
}

const CONTROL_OR_FORMAT = /[\p{Cc}\p{Cf}]/gu;

/**
 * A holder name made safe to print on a document and show on a public page:
 * control and format characters (bidi overrides, zero-width joiners) are
 * dropped and whitespace runs collapse to one space. Combining marks (Mn),
 * which Thai vowels and tone marks are, are left alone. Returns null when
 * nothing printable remains or the result is over `maxLength`.
 */
export function cleanHolderName(input: string, maxLength = 60): string | null {
  const cleaned = input
    .replace(/\s+/gu, " ")
    .replace(CONTROL_OR_FORMAT, "")
    .replace(/\s+/gu, " ")
    .trim();
  return cleaned.length >= 1 && cleaned.length <= maxLength ? cleaned : null;
}

// ---- Causes -----------------------------------------------------------------

// Names match the iOS catalog (CompassionLibrary + Localizable.xcstrings).
const CAUSE_LABELS: Record<string, Record<PassportLocale, string>> = {
  peace: { en: "Peace & Well-being", th: "สันติภาพและความเป็นอยู่ที่ดี" },
  healthcare: { en: "Healthcare", th: "สุขภาพ" },
  education: { en: "Education", th: "การศึกษา" },
  nature: { en: "Nature", th: "ธรรมชาติ" },
  community: { en: "Community", th: "ชุมชน" },
};
const OTHER_CAUSES: Record<PassportLocale, string> = { en: "Other causes", th: "ประเด็นอื่น ๆ" };

export function causeLabel(causeId: string, locale: PassportLocale): string {
  return (Object.hasOwn(CAUSE_LABELS, causeId) ? CAUSE_LABELS[causeId]! : OTHER_CAUSES)[locale];
}

// ---- Builder ----------------------------------------------------------------

/** One award ledger row, as much of one as the passport reads. */
export interface LedgerAward {
  id: string;
  kind: string;
  plantId: string | null;
  sunlight: number;
  dayKey: string;
  timezone: string;
  createdAt: Date;
}

/** A plant as the member sees it now, copy already translated. */
export interface CatalogPlant {
  id: string;
  name: string;
  tagline: string;
  palette: string;
  stages: Array<{
    /** Only a tie-break for equal displayOrder; never stored in the record. */
    id: string;
    name: string;
    displayOrder: number;
    sunlightRequired: number;
    artPath: string | null;
  }>;
}

export interface PassportSource {
  locale: PassportLocale;
  /** Already resolved: User.timezone, else the request's, else Asia/Bangkok. */
  timezone: string;
  holderName: string;
  memberSince: Date;
  selectedPlantId: string | null;
  plants: CatalogPlant[];
  progress: Array<{ plantId: string; sunlight: number }>;
  awards: LedgerAward[];
  sessions: Array<{ durationSeconds: number; completedAt: Date }>;
  gifts: Array<{ causeId: string; hearts: number; firstAt: Date }>;
  peaceMessages: { count: number; firstAt: Date | null };
}

function byLedgerOrder(a: LedgerAward, b: LedgerAward): number {
  const t = a.createdAt.getTime() - b.createdAt.getTime();
  if (t !== 0) return t;
  return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
}

function earliest(instants: Date[]): Date | null {
  let min: Date | null = null;
  for (const instant of instants) if (!min || instant < min) min = instant;
  return min;
}

/**
 * The day each threshold was first met by the plant's ledger, in the zone of
 * the award that met it. `credits` must be in ledger order. A threshold the
 * ledger never reaches stays null.
 */
function thresholdDays(thresholds: number[], credits: LedgerAward[], fallbackZone: string) {
  const days: Array<string | null> = thresholds.map(() => null);
  let total = 0;
  for (const award of credits) {
    total += award.sunlight;
    thresholds.forEach((threshold, i) => {
      if (days[i] === null && total >= threshold) {
        days[i] = localDay(award.createdAt, resolveTimeZone(award.timezone, fallbackZone));
      }
    });
    if (days.every((d) => d !== null)) break;
  }
  return days;
}

function buildPlant(
  plant: CatalogPlant,
  sunlight: number,
  selected: boolean,
  credits: LedgerAward[],
  timezone: string,
): SnapshotPlant {
  const stages = [...plant.stages].sort(
    (a, b) => a.displayOrder - b.displayOrder || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0),
  );
  const currentIndex = deriveStageIndex(stages, sunlight);
  const days = thresholdDays(
    stages.map((s) => s.sunlightRequired),
    credits,
    timezone,
  );
  return {
    plantId: plant.id,
    name: plant.name,
    tagline: plant.tagline,
    palette: plant.palette,
    selected,
    sunlight,
    nextThreshold: stages[currentIndex + 1]?.sunlightRequired ?? null,
    stages: stages.map((stage, index) => {
      const reached = stages.length > 0 && index <= currentIndex;
      return {
        index,
        name: stage.name,
        sunlightRequired: stage.sunlightRequired,
        reached,
        reachedOn: reached ? days[index]! : null,
        artPath: stage.artPath,
      };
    }),
  };
}

/**
 * Every plant the member has grown: each with sunlight above 0, plus the
 * selected plant even at 0. Selected first, then by first credited sunlight,
 * oldest first. A plant missing from the catalog (deleted) is skipped.
 */
function buildPlants(source: PassportSource): SnapshotPlant[] {
  const catalog = new Map(source.plants.map((p) => [p.id, p]));
  const sunlight = new Map(source.progress.map((p) => [p.plantId, p.sunlight]));

  const credits = new Map<string, LedgerAward[]>();
  for (const award of [...source.awards].sort(byLedgerOrder)) {
    if (award.plantId === null || award.sunlight <= 0) continue;
    const list = credits.get(award.plantId) ?? [];
    list.push(award);
    credits.set(award.plantId, list);
  }

  const grown = new Set<string>();
  for (const [plantId, value] of sunlight) if (value > 0) grown.add(plantId);
  if (source.selectedPlantId) grown.add(source.selectedPlantId);

  const firstCredit = (plantId: string) => credits.get(plantId)?.[0]?.createdAt.getTime() ?? Infinity;
  const ordered = [...grown]
    .filter((plantId) => catalog.has(plantId))
    .sort((a, b) => {
      if (a === source.selectedPlantId) return -1;
      if (b === source.selectedPlantId) return 1;
      const t = firstCredit(a) - firstCredit(b);
      if (t !== 0 && !Number.isNaN(t)) return t;
      return a < b ? -1 : a > b ? 1 : 0;
    });

  return ordered.map((plantId) =>
    buildPlant(
      catalog.get(plantId)!,
      sunlight.get(plantId) ?? 0,
      plantId === source.selectedPlantId,
      credits.get(plantId) ?? [],
      source.timezone,
    ),
  );
}

export function buildPassport(source: PassportSource): PassportSnapshot {
  const tz = source.timezone;
  const dayOf = (instant: Date | null) => (instant ? localDay(instant, tz) : null);

  const sessionDays = new Set(source.sessions.map((s) => localDay(s.completedAt, tz)));
  const totalSeconds = source.sessions.reduce((sum, s) => sum + s.durationSeconds, 0);

  const pauseDays = source.awards
    .filter((a) => a.kind === "PAUSE_ATTENDED")
    .map((a) => a.dayKey)
    .sort();

  const compassion = source.gifts
    .map((gift) => ({
      causeId: gift.causeId,
      label: causeLabel(gift.causeId, source.locale),
      hearts: gift.hearts,
      firstGivenOn: localDay(gift.firstAt, tz),
    }))
    .sort((a, b) =>
      a.firstGivenOn !== b.firstGivenOn
        ? a.firstGivenOn < b.firstGivenOn ? -1 : 1
        : a.causeId < b.causeId ? -1 : a.causeId > b.causeId ? 1 : 0,
    );

  return {
    schemaVersion: 1,
    locale: source.locale,
    timezone: tz,
    holder: { name: source.holderName, memberSince: localDay(source.memberSince, tz) },
    plants: buildPlants(source),
    practice: {
      sessions: source.sessions.length,
      minutes: Math.floor(totalSeconds / 60),
      practiceDays: sessionDays.size,
      firstSessionOn: dayOf(earliest(source.sessions.map((s) => s.completedAt))),
    },
    pause: { attended: pauseDays.length, firstOn: pauseDays[0] ?? null },
    compassion,
    peaceMessages: {
      count: source.peaceMessages.count,
      firstOn: dayOf(source.peaceMessages.firstAt),
    },
  };
}
