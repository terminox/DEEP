// Central place that turns Prisma rows into the JSON shapes clients receive.
// Keeping these here means the iOS DTOs and the admin types have one contract
// to track. Media paths are projected to absolute URLs.
import type {
  User,
  SoundCategory,
  SoundCollection,
  SoundTrack,
  SoundTeacher,
  TrackLyrics,
  QuizQuestion,
  QuizOption,
  Plant,
  PlantStage,
  HeartSpend,
  Playlist,
  PlaylistItem,
  MoodEntry,
} from "@prisma/client";
import { mediaUrl } from "./media.js";
import { translate } from "./translations.js";
import { deriveStageIndex } from "./awardRules.js";
import type { AwardOutcome, WalletSummary } from "./awards.js";
import {
  isCollectionLocked,
  isTrackLocked,
  type ContentAccess,
} from "./premiumContent.js";

export function serializeUser(u: User) {
  return {
    id: u.id,
    email: u.email,
    displayName: u.displayName,
    role: u.role,
    createdAt: u.createdAt.toISOString(),
  };
}

// ---- DEEP Sound ----
//
// Every content serializer takes a REQUIRED `access` (see lib/premiumContent):
// the highest content tier this response may open. Locked content keeps every field
// the lock UI renders and loses only `audioUrl` (null). `isLocked` is the
// effective answer, so the client never re-derives collection-to-track
// inheritance. `accessTier` is the item's own tier, for the badge; `isPremium`
// (= accessTier != FREE) stays for store builds that predate tiers.

/**
 * `collection` is the track's parent, needed because a collection's tier
 * locks its free tracks. Pass null only where the parent is not at hand (an
 * admin write); a locked view then fails closed.
 */
export function serializeTrack(
  t: SoundTrack & { lyrics?: { languageCode: string }[] },
  access: ContentAccess,
  collection: Pick<SoundCollection, "accessTier"> | null,
) {
  const isLocked = isTrackLocked(t, collection, access);
  return {
    id: t.id,
    title: translate("SOUND_TRACK", t.id, "title", t.title),
    durationSeconds: t.durationSeconds,
    kind: t.kind, // INSTRUMENTAL | GUIDED
    // Withheld rather than swapped for a placeholder: the file under /media is
    // public to anyone holding the URL, so the URL is the thing we keep back.
    audioUrl: isLocked ? null : mediaUrl(t.audioPath),
    isPremium: t.accessTier !== "FREE",
    accessTier: t.accessTier,
    isLocked,
    // The admin's Hide/Show reads it; the app only ever receives visible rows.
    isActive: t.isActive,
    displayOrder: t.displayOrder,
    lyricsLanguages: (t.lyrics ?? []).map((l) => l.languageCode),
    teacherId: t.teacherId ?? null,
  };
}

export function serializeTeacher(t: SoundTeacher) {
  return {
    id: t.id,
    name: t.name,
    bio: t.bio,
    imageUrl: mediaUrl(t.imageUrl),
  };
}

/**
 * The teachers a collection can offer, read off the tracks it serves: so a
 * teacher whose every track here is hidden drops out with them, and a
 * collection with no teacher on any track gets an empty list (no teacher row
 * in the app). Ordered by each teacher's first track, which the admin already
 * orders, so the row follows the list beneath it.
 */
function teachersOf(tracks: { teacher?: SoundTeacher | null }[]) {
  const seen = new Map<string, SoundTeacher>();
  for (const t of tracks) {
    if (t.teacher && !seen.has(t.teacher.id)) seen.set(t.teacher.id, t.teacher);
  }
  return [...seen.values()].map(serializeTeacher);
}

type TrackWithExtras = SoundTrack & {
  lyrics?: { languageCode: string }[];
  teacher?: SoundTeacher | null;
};

export function serializeCollection(
  c: SoundCollection & {
    tracks?: TrackWithExtras[];
    _count?: { tracks: number };
  },
  access: ContentAccess,
) {
  return {
    id: c.id,
    categoryId: c.categoryId,
    title: translate("SOUND_COLLECTION", c.id, "title", c.title),
    subtitle: translate("SOUND_COLLECTION", c.id, "subtitle", c.subtitle),
    palette: c.palette,
    imageUrl: mediaUrl(c.imageUrl),
    isPremium: c.accessTier !== "FREE",
    accessTier: c.accessTier,
    isLocked: isCollectionLocked(c, access),
    isActive: c.isActive,
    displayOrder: c.displayOrder,
    trackCount: c._count?.tracks ?? c.tracks?.length,
    tracks: c.tracks ? c.tracks.map((t) => serializeTrack(t, access, c)) : undefined,
    teachers: c.tracks ? teachersOf(c.tracks) : undefined,
  };
}

export function serializeCategory(
  cat: SoundCategory & {
    collections?: (SoundCollection & {
      tracks?: TrackWithExtras[];
      _count?: { tracks: number };
    })[];
    _count?: { collections: number };
  },
  access: ContentAccess,
) {
  return {
    id: cat.id,
    slug: cat.slug,
    title: translate("SOUND_CATEGORY", cat.id, "title", cat.title),
    isActive: cat.isActive,
    displayOrder: cat.displayOrder,
    collectionCount: cat._count?.collections,
    collections: cat.collections
      ? cat.collections.map((c) => serializeCollection(c, access))
      : undefined,
  };
}

export function serializeLyrics(l: TrackLyrics) {
  return {
    id: l.id,
    trackId: l.trackId,
    languageCode: l.languageCode,
    content: l.content,
  };
}

// ---- Playlists ----

// The origin collection rides along without its tracks: a kept-track row needs
// the artwork and the name of where the sound came from, nothing more.
type PlaylistItemWithTrack = PlaylistItem & {
  track: SoundTrack & {
    collection: SoundCollection;
    lyrics?: { languageCode: string }[];
  };
};

// Anyone may keep a locked track (the catalogue is visible), but a kept row
// withholds its URL from a caller below its tier exactly as the shelf does.
export function serializePlaylistItem(i: PlaylistItemWithTrack, access: ContentAccess) {
  return {
    id: i.id,
    savedAt: i.createdAt.toISOString(),
    track: serializeTrack(i.track, access, i.track.collection),
    collection: serializeCollection(i.track.collection, access),
  };
}

export function serializePlaylist(
  p: Playlist & { items?: PlaylistItemWithTrack[] },
  access: ContentAccess,
) {
  return {
    id: p.id,
    name: p.name,
    isDefault: p.isDefault,
    trackCount: p.items?.length ?? 0,
    updatedAt: p.updatedAt.toISOString(),
    items: p.items ? p.items.map((i) => serializePlaylistItem(i, access)) : undefined,
  };
}

export function serializeOnboardingConfig(
  questions: (QuizQuestion & { options: QuizOption[] })[],
  trees: Plant[],
  // From RemoteConfig. The apps read a missing field as false too, so an app
  // talking to a server older than this field also skips the paywall step, and
  // hides "Forgot password?".
  switches: { showPaywall: boolean; showForgotPassword: boolean; inviteHearts: boolean },
) {
  return {
    showPaywall: switches.showPaywall,
    showForgotPassword: switches.showForgotPassword,
    inviteHearts: switches.inviteHearts,
    questions: questions.map((q) => ({
      id: q.id,
      prompt: translate("QUIZ_QUESTION", q.id, "prompt", q.prompt),
      options: q.options
        .slice()
        .sort((a, b) => a.displayOrder - b.displayOrder)
        .map((o) => ({
          id: o.key,
          title: translate("QUIZ_OPTION", o.id, "title", o.title),
          subtitle: translate("QUIZ_OPTION", o.id, "subtitle", o.subtitle),
          palette: o.palette,
        })),
    })),
    mindTrees: trees.map((t) => ({
      id: t.id,
      name: translate("PLANT", t.id, "name", t.name),
      tagline: translate("PLANT", t.id, "tagline", t.tagline),
      imageUrl: mediaUrl(t.imageUrl),
      palette: t.palette,
    })),
  };
}

// ---- Mind Garden plants + hearts ----

/**
 * `isLocked` is required for the same reason ContentAccess is: the caller
 * decides it through lib/premiumContent (isPlantLocked), so no route can ship a
 * plant without having answered. A locked plant is fully visible; only
 * selecting it is refused.
 */
export function serializePlant(p: Plant, isLocked: boolean) {
  return {
    id: p.id,
    name: translate("PLANT", p.id, "name", p.name),
    tagline: translate("PLANT", p.id, "tagline", p.tagline),
    imageUrl: mediaUrl(p.imageUrl),
    palette: p.palette,
    displayOrder: p.displayOrder,
    isPremium: p.accessTier !== "FREE",
    accessTier: p.accessTier,
    isLocked,
    isDefault: p.isDefault,
    isActive: p.isActive,
  };
}

export function serializePlantStage(s: PlantStage) {
  return {
    id: s.id,
    plantId: s.plantId,
    name: translate("PLANT_STAGE", s.id, "name", s.name),
    displayOrder: s.displayOrder,
    sunlightRequired: s.sunlightRequired,
    mascotUrl: mediaUrl(s.mascotPath),
    mascotBgUrl: mediaUrl(s.mascotBgPath),
    heroVideoUrl: mediaUrl(s.heroVideoPath),
  };
}

export function serializePlantWithStages(
  p: Plant & { stages: PlantStage[] },
  isLocked: boolean,
) {
  return {
    ...serializePlant(p, isLocked),
    stages: p.stages
      .slice()
      .sort((a, b) => a.displayOrder - b.displayOrder)
      .map(serializePlantStage),
  };
}

export function serializeWallet(w: WalletSummary) {
  return {
    heartsBalance: w.heartsBalance,
    heartsEarned: w.heartsEarned,
    heartsGiven: w.heartsGiven,
    earnedToday: w.earnedToday,
    remainingToday: w.remainingToday,
    dailyCap: w.dailyCap,
    givenByCategory: w.givenByCategory,
  };
}

export function serializeAwardOutcome(o: AwardOutcome) {
  return {
    kind: o.kind,
    granted: o.granted,
    heartsGranted: o.hearts,
    sunlightGranted: o.sunlight,
    plantId: o.plantId,
    cappedBy: o.cappedBy,
  };
}

/** The `/me/garden` garden shape: the selected plant at its earned stage. */
export function serializeGarden(
  plant: Plant,
  stages: PlantStage[],
  sunlight: number,
  sunlightByPlant: Record<string, number>,
) {
  const ordered = stages.slice().sort((a, b) => a.displayOrder - b.displayOrder);
  return {
    // Never locked: it is the plant this person is growing. A selected plant
    // is either one they were allowed to pick or one they hold progress on, and
    // both stay theirs through a lapse (grandfathering, see isPlantLocked).
    selectedPlant: serializePlant(plant, false),
    sunlight,
    currentStageIndex: deriveStageIndex(ordered, sunlight),
    stages: ordered.map(serializePlantStage),
    sunlightByPlant,
  };
}

export function serializeSpend(s: HeartSpend) {
  return {
    id: s.id,
    amount: s.amount,
    category: s.category,
    projectId: s.projectId,
    createdAt: s.createdAt.toISOString(),
  };
}

export function serializeMoodEntry(e: MoodEntry) {
  return {
    dayKey: e.dayKey,
    tone: e.tone,
    note: e.note,
    updatedAt: e.updatedAt.toISOString(),
  };
}
