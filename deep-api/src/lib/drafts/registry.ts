// The one map of what can be staged. Everything else in this module - staging,
// overlay, validation, publish ordering - is generic and reads from here, so
// adding a tenth staged entity means adding one entry, not touching five files.
import { AccessTier, type DraftEntity, type Prisma, type PrismaClient } from "@prisma/client";
import { z } from "zod";
import { mediaRefSchema } from "../upload.js";

/** A Prisma client or an interactive-transaction client. */
export type Db = PrismaClient | Prisma.TransactionClient;

/** Points at one live-or-staged record. */
export interface DraftRef {
  entity: DraftEntity;
  entityId: string;
}

export type AnyRow = Record<string, unknown>;

export interface EntitySpec {
  entity: DraftEntity;
  /** Human name for the review screen: "Collection", "Track". */
  noun: string;
  /** Which area of the admin the change belongs to, for grouping. */
  area: "sound" | "garden" | "pause" | "app";
  /** The Prisma delegate, resolved against whichever client is in play. */
  delegate: (db: Db) => {
    findUnique(args: AnyRow): Promise<AnyRow | null>;
    findMany(args?: AnyRow): Promise<AnyRow[]>;
    create(args: AnyRow): Promise<AnyRow>;
    update(args: AnyRow): Promise<AnyRow>;
    delete(args: AnyRow): Promise<AnyRow>;
  };
  /** Full body for a create; the same zod objects the routes already validate with. */
  createSchema: z.ZodTypeAny;
  /** Column defaults applied to a staged create, so publish writes a complete row. */
  defaults?: AnyRow;
  /** Row label for the review screen. */
  label: (row: AnyRow) => string;
  /** The parent this record hangs off, if any. Drives grouping and publish order. */
  parentOf: (row: AnyRow) => DraftRef | null;
  /**
   * Other records this one points at without belonging to them (a track's
   * teacher). Read from a draft's patch: publishing it pulls in any of these
   * still staged for creation, and a reference to nothing blocks the publish.
   */
  refsOf?: (row: AnyRow) => DraftRef[];
  /** Entities deleted by the database when this row goes, for delete-impact preview. */
  cascadesTo?: DraftEntity[];
  /** Columns that must be unique, checked across live rows AND pending creates. */
  uniqueFields?: string[];
  /** Mints the id for a staged create. Defaults to a uuid. */
  mintId?: (patch: AnyRow) => string;
  /** True when the model has an `updatedAt` we can use for conflict detection. */
  versioned: boolean;
  /**
   * Singletons (PauseConfig, RemoteConfig) are upserted rather than created,
   * and their id is fixed, so publish must not try to insert a second row.
   */
  singleton?: { id: unknown };
  /** Coerces a staged id back to the column type. Only the singletons are non-string. */
  parseId?: (id: string) => unknown;
  /** Last step before publish writes a create or update: derived columns. */
  toRow?: (data: AnyRow) => AnyRow;
}

/**
 * Keeps the legacy `isPremium` column in step with `accessTier` on every
 * publish, for the pre-tier API revision still serving during a deploy. It sees
 * Supporter content as premium, so it never unlocks too much. A staged
 * `isPremium` key (from that old revision's admin) is dropped, never written:
 * accessTier is the only source. Delete with the column next release.
 */
export function withLegacyPremium(data: AnyRow): AnyRow {
  const { isPremium: _legacy, ...row } = data;
  return typeof row.accessTier === "string" ? { ...row, isPremium: row.accessTier !== "FREE" } : row;
}

const palette = z.enum(["tide", "dusk", "bloom", "ember", "mist", "aurora", "dawn"]);
const hms = z.string().regex(/^\d{2}:\d{2}:\d{2}$/, "expected HH:mm:ss");

/** Rejects the ids Postgres would choke on and keeps parentKey unambiguous. */
export const plantIdSchema = z
  .string()
  .trim()
  .regex(/^[a-z0-9-]{2,32}$/, "plant id must be 2-32 chars of a-z, 0-9 or -");

// ---- Body schemas, shared with the routes ----

export const categoryBody = z.object({
  slug: z.string().trim().min(1),
  title: z.string().trim().min(1),
  displayOrder: z.number().int().optional(),
  isActive: z.boolean().optional(),
});

export const collectionBody = z.object({
  categoryId: z.string(),
  title: z.string().trim().min(1),
  subtitle: z.string().trim().min(1),
  palette,
  imageUrl: mediaRefSchema.nullable().optional(),
  accessTier: z.nativeEnum(AccessTier).optional(),
  isActive: z.boolean().optional(),
  displayOrder: z.number().int().optional(),
});

export const trackBody = z.object({
  collectionId: z.string(),
  title: z.string().trim().min(1),
  durationSeconds: z.number().int().positive(),
  kind: z.enum(["INSTRUMENTAL", "GUIDED"]).optional(),
  audioPath: mediaRefSchema.nullable().optional(),
  accessTier: z.nativeEnum(AccessTier).optional(),
  isActive: z.boolean().optional(),
  displayOrder: z.number().int().optional(),
  teacherId: z.string().min(1).nullable().optional(),
});

export const teacherBody = z.object({
  name: z.string().trim().min(1),
  bio: z.string().trim().nullable().optional(),
  imageUrl: mediaRefSchema.nullable().optional(),
});

export const lyricsBody = z.object({
  trackId: z.string(),
  languageCode: z.string().trim().min(2),
  content: z.string(),
});

export const plantBody = z.object({
  id: plantIdSchema,
  name: z.string().trim().min(1),
  tagline: z.string().trim().min(1),
  imageUrl: mediaRefSchema.nullable().optional(),
  palette: z.string().trim().min(1),
  displayOrder: z.number().int().optional(),
  accessTier: z.nativeEnum(AccessTier).optional(),
  isDefault: z.boolean().optional(),
  isActive: z.boolean().optional(),
});

export const plantStageBody = z.object({
  plantId: z.string(),
  name: z.string().trim().min(1),
  displayOrder: z.number().int().optional(),
  sunlightRequired: z.number().int().min(0).optional(),
  mascotPath: mediaRefSchema.nullable().optional(),
  mascotBgPath: mediaRefSchema.nullable().optional(),
  heroVideoPath: mediaRefSchema.nullable().optional(),
});

// What every session of the day shares. *When* they happen is `pauseSlotBody`.
export const pauseConfigBody = z.object({
  timezone: z.string().trim().min(1),
  lobbyAudioPath: mediaRefSchema,
  meditationAudioPath: mediaRefSchema,
  // Optional because the file is the authority: PUT /admin/pause/config reads
  // each track's real length off disk and stages that. Only an absolute
  // third-party URL, which we can't measure, needs a number sent with it. Both
  // columns carry a default, so a create is complete without either.
  lobbyDurationSeconds: z.number().int().positive().optional(),
  meditationDurationSeconds: z.number().int().positive().optional(),
});

// Server-side switches the apps read. Each admin panel saves only its own
// switch, so every field is optional and a missing one keeps its live value;
// the registry's `defaults` complete a staged create.
export const remoteConfigBody = z.object({
  onboardingPaywall: z.boolean().optional(),
  passwordReset: z.boolean().optional(),
  inviteHearts: z.boolean().optional(),
});

// One daily session, times only. Nothing else belongs here: the timezone, both
// tracks and their measured lengths are shared by every session of the day.
export const pauseSlotBody = z.object({
  lobbyStart: hms,
  welcomeStart: hms,
  meditationStart: hms,
  windowEnd: hms,
});

export const welcomeMessageBody = z.object({
  text: z.string().trim().min(1),
  displayOrder: z.number().int().optional(),
  isActive: z.boolean().optional(),
});

export const intentionBody = z.object({
  key: z.string().trim().min(1),
  label: z.string().trim().min(1),
  displayOrder: z.number().int().optional(),
  isActive: z.boolean().optional(),
});

// ---- The registry ----

function str(row: AnyRow, key: string): string {
  const v = row[key];
  return typeof v === "string" ? v : "";
}

export const REGISTRY: Record<DraftEntity, EntitySpec> = {
  SOUND_CATEGORY: {
    entity: "SOUND_CATEGORY",
    noun: "Category",
    area: "sound",
    delegate: (db) => db.soundCategory as never,
    createSchema: categoryBody,
    defaults: { displayOrder: 0, isActive: true },
    label: (r) => str(r, "title") || str(r, "slug"),
    parentOf: () => null,
    cascadesTo: ["SOUND_COLLECTION", "SOUND_TRACK", "TRACK_LYRICS"],
    uniqueFields: ["slug"],
    versioned: true,
  },

  SOUND_COLLECTION: {
    entity: "SOUND_COLLECTION",
    noun: "Collection",
    area: "sound",
    delegate: (db) => db.soundCollection as never,
    createSchema: collectionBody,
    defaults: { imageUrl: null, accessTier: "FREE", isActive: true, displayOrder: 0 },
    label: (r) => str(r, "title"),
    parentOf: (r) => ({ entity: "SOUND_CATEGORY", entityId: str(r, "categoryId") }),
    cascadesTo: ["SOUND_TRACK", "TRACK_LYRICS"],
    toRow: withLegacyPremium,
    versioned: true,
  },

  SOUND_TRACK: {
    entity: "SOUND_TRACK",
    noun: "Track",
    area: "sound",
    delegate: (db) => db.soundTrack as never,
    createSchema: trackBody,
    defaults: {
      kind: "INSTRUMENTAL",
      audioPath: null,
      accessTier: "FREE",
      isActive: true,
      displayOrder: 0,
      teacherId: null,
    },
    label: (r) => str(r, "title"),
    parentOf: (r) => ({ entity: "SOUND_COLLECTION", entityId: str(r, "collectionId") }),
    refsOf: (r) => {
      const teacherId = str(r, "teacherId");
      return teacherId ? [{ entity: "SOUND_TEACHER", entityId: teacherId }] : [];
    },
    cascadesTo: ["TRACK_LYRICS"],
    toRow: withLegacyPremium,
    versioned: true,
  },

  TRACK_LYRICS: {
    entity: "TRACK_LYRICS",
    noun: "Lyrics",
    area: "sound",
    delegate: (db) => db.trackLyrics as never,
    createSchema: lyricsBody,
    label: (r) => str(r, "languageCode").toUpperCase(),
    parentOf: (r) => ({ entity: "SOUND_TRACK", entityId: str(r, "trackId") }),
    versioned: true,
  },

  // Not a parent of its tracks: a track belongs to its collection and only
  // names a teacher (refsOf), so deleting a teacher leaves the tracks in place
  // with no teacher (onDelete: SetNull) rather than taking them along.
  SOUND_TEACHER: {
    entity: "SOUND_TEACHER",
    noun: "Teacher",
    area: "sound",
    delegate: (db) => db.soundTeacher as never,
    createSchema: teacherBody,
    defaults: { bio: null, imageUrl: null },
    label: (r) => str(r, "name"),
    parentOf: () => null,
    versioned: true,
  },

  PLANT: {
    entity: "PLANT",
    noun: "Plant",
    area: "garden",
    delegate: (db) => db.plant as never,
    createSchema: plantBody,
    defaults: {
      imageUrl: null,
      displayOrder: 0,
      accessTier: "FREE",
      isDefault: false,
      isActive: true,
    },
    label: (r) => str(r, "name") || str(r, "id"),
    parentOf: () => null,
    cascadesTo: ["PLANT_STAGE"],
    // The plant id IS the slug, chosen by the admin, so it is the unique field.
    uniqueFields: ["id"],
    mintId: (patch) => str(patch, "id"),
    toRow: withLegacyPremium,
    versioned: true,
  },

  PLANT_STAGE: {
    entity: "PLANT_STAGE",
    noun: "Stage",
    area: "garden",
    delegate: (db) => db.plantStage as never,
    createSchema: plantStageBody,
    defaults: {
      displayOrder: 0,
      sunlightRequired: 0,
      mascotPath: null,
      mascotBgPath: null,
      heroVideoPath: null,
    },
    label: (r) => str(r, "name"),
    parentOf: (r) => ({ entity: "PLANT", entityId: str(r, "plantId") }),
    versioned: false,
  },

  PAUSE_CONFIG: {
    entity: "PAUSE_CONFIG",
    noun: "Global Pause schedule",
    area: "pause",
    delegate: (db) => db.pauseConfig as never,
    createSchema: pauseConfigBody,
    label: () => "Global Pause schedule",
    parentOf: () => null,
    versioned: true,
    singleton: { id: 1 },
    parseId: () => 1,
  },

  REMOTE_CONFIG: {
    entity: "REMOTE_CONFIG",
    noun: "Remote config",
    area: "app",
    delegate: (db) => db.remoteConfig as never,
    createSchema: remoteConfigBody,
    defaults: { onboardingPaywall: false, passwordReset: false, inviteHearts: true },
    label: () => "Remote config",
    parentOf: () => null,
    versioned: true,
    singleton: { id: 1 },
    parseId: () => 1,
  },

  PAUSE_SLOT: {
    entity: "PAUSE_SLOT",
    noun: "Session time",
    area: "pause",
    delegate: (db) => db.pauseSlot as never,
    createSchema: pauseSlotBody,
    label: (r) => `${str(r, "meditationStart").slice(0, 5)} session`,
    // Deliberately parentless. Hanging sessions off PAUSE_CONFIG would group
    // them on the review screen for free, but parentKey also means lifecycle
    // ownership: discarding a config edit would throw away every staged session
    // with it, and a config delete would claim to remove them. The config is
    // shared settings, not a container — and `area: "pause"` already groups
    // them where it matters.
    parentOf: () => null,
    // Two sessions cannot begin their meditation at the same instant. Mirrors
    // the database unique, and catches two staged creates colliding before
    // either reaches it.
    uniqueFields: ["meditationStart"],
    versioned: true,
  },

  PAUSE_WELCOME_MESSAGE: {
    entity: "PAUSE_WELCOME_MESSAGE",
    noun: "Welcome message",
    area: "pause",
    delegate: (db) => db.pauseWelcomeMessage as never,
    createSchema: welcomeMessageBody,
    defaults: { displayOrder: 0, isActive: true },
    label: (r) => str(r, "text").slice(0, 60),
    parentOf: () => null,
    versioned: false,
  },

  PAUSE_INTENTION: {
    entity: "PAUSE_INTENTION",
    noun: "Intention",
    area: "pause",
    delegate: (db) => db.pauseIntentionOption as never,
    createSchema: intentionBody,
    defaults: { displayOrder: 0, isActive: true },
    label: (r) => str(r, "label") || str(r, "key"),
    parentOf: () => null,
    uniqueFields: ["key"],
    versioned: false,
  },
};

export function specFor(entity: DraftEntity): EntitySpec {
  return REGISTRY[entity];
}

/** Parent-before-child. Publish creates in this order and deletes in reverse. */
export const PUBLISH_ORDER: DraftEntity[] = [
  "REMOTE_CONFIG",
  "PAUSE_CONFIG",
  "PAUSE_SLOT",
  "PAUSE_WELCOME_MESSAGE",
  "PAUSE_INTENTION",
  "SOUND_CATEGORY",
  "SOUND_COLLECTION",
  "SOUND_TEACHER",
  "SOUND_TRACK",
  "TRACK_LYRICS",
  "PLANT",
  "PLANT_STAGE",
];

export function refKey(ref: DraftRef): string {
  return `${ref.entity}:${ref.entityId}`;
}

export function parseRefKey(key: string): DraftRef {
  const at = key.indexOf(":");
  return {
    entity: key.slice(0, at) as DraftEntity,
    entityId: key.slice(at + 1),
  };
}
