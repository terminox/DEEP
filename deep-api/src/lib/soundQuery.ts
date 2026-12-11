// The one definition of "sound content the app is allowed to see".
//
// Prisma's nested `include` filters do not cascade: without a `where` at every
// level, a visible collection under a hidden category still comes back. Both
// /sound/home and /pause/home load the identical tree, so they share this
// fragment rather than each carrying three where clauses that can drift apart.
//
// Note this is about VISIBILITY, not publication. Unpublished content has no
// row at all until an admin publishes it (see lib/drafts), so nothing here
// gates drafts - isActive exists to pull LIVE content down without deleting it.

export const VISIBLE_TRACKS = {
  where: { isActive: true },
  orderBy: { displayOrder: "asc" },
  include: { lyrics: { select: { languageCode: true } }, teacher: true },
} as const;

export const VISIBLE_COLLECTIONS = {
  where: { isActive: true },
  orderBy: { displayOrder: "asc" },
  include: { tracks: VISIBLE_TRACKS },
} as const;

/** Args for `prisma.soundCategory.findMany` returning the full visible tree. */
export const VISIBLE_CATEGORY_TREE = {
  where: { isActive: true },
  orderBy: { displayOrder: "asc" },
  include: { collections: VISIBLE_COLLECTIONS },
} as const;

/**
 * A single track the app is allowed to reach: visible itself, and under a
 * visible collection and category. Deleting is not the only way content leaves
 * the shelves, so everything that resolves a track by id - direct fetch, the
 * completion award, a saved playlist row - filters through this.
 */
//
// Visibility is not entitlement: a premium track is visible here and LOCKED by
// lib/premiumContent.ts (isTrackLocked), which withholds only its audio URL.
export const VISIBLE_TRACK = {
  isActive: true,
  collection: { isActive: true, category: { isActive: true } },
} as const;
