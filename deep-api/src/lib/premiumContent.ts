// Membership content locks: the one place that decides whether a piece of
// content is locked for the caller. Serializers and routes ask these
// predicates; nothing else re-derives the rule from `accessTier` columns.
//
// Content carries a tier, FREE < SUPPORTER < PREMIUM. A caller opens content
// whose tier is at or below their own (a non-member is FREE).
//
// Locked content stays VISIBLE. Title, artwork, palette, duration, track count
// and lyric languages all still ship, because a visible-but-locked catalogue is
// what the paywall sells. What a locked track withholds is its playable URL.
//
// Be honest about what this protects. The files under /media are served
// statically to anyone holding a URL; there is no per-request check on the
// bytes. The protection is that we stop telling non-members what the locked
// URLs are. A URL that leaked (shared, logged, cached from a member's session)
// still plays. Signed, expiring media URLs are the follow-up if that matters.
import type { AccessTier } from "@prisma/client";
import type { FastifyReply, FastifyRequest } from "fastify";
import { requestMemberTier } from "./entitlement.js";

const RANK: Record<AccessTier, number> = { FREE: 0, SUPPORTER: 1, PREMIUM: 2 };

/** The higher of two tiers. */
export function maxAccessTier(a: AccessTier, b: AccessTier): AccessTier {
  return RANK[a] >= RANK[b] ? a : b;
}

/**
 * Who the response being built is for: the highest content tier it may open.
 * Deliberately required on every content serializer rather than defaulted: a
 * default of "everything" fails open the day a new route forgets it, and a
 * default of "free" quietly breaks the admin panel. Making it required turns
 * that into a compile error.
 */
export type ContentAccess = { readonly tier: AccessTier };

/** The admin panel's view: every URL, whatever the admin's own standing. */
export const ADMIN_ACCESS: ContentAccess = Object.freeze({ tier: "PREMIUM" });

/** The view for a caller with no membership. */
export const LOCKED_ACCESS: ContentAccess = Object.freeze({ tier: "FREE" });

function opens(access: ContentAccess, content: AccessTier): boolean {
  return RANK[access.tier] >= RANK[content];
}

/** A collection is locked iff its tier is above the caller's. */
export function isCollectionLocked(
  collection: { accessTier: AccessTier },
  access: ContentAccess,
): boolean {
  return !opens(access, collection.accessTier);
}

/**
 * The tier a track effectively needs: its own or its collection's, whichever
 * is higher. A Premium collection locks its free tracks too: the album is the
 * product.
 */
export function trackAccessTier(
  track: { accessTier: AccessTier },
  collection: { accessTier: AccessTier },
): AccessTier {
  return maxAccessTier(track.accessTier, collection.accessTier);
}

/**
 * A track is locked iff its effective tier (see trackAccessTier) is above the
 * caller's.
 *
 * `collection` is null only where the parent is genuinely not at hand (an
 * admin write echoing a staged track). That case fails CLOSED for any view
 * below the top tier: a track whose parent we did not look at is never handed
 * out on the assumption that the parent is free.
 */
export function isTrackLocked(
  track: { accessTier: AccessTier },
  collection: { accessTier: AccessTier } | null,
  access: ContentAccess,
): boolean {
  if (access.tier === "PREMIUM") return false;
  if (collection === null) return true;
  return !opens(access, trackAccessTier(track, collection));
}

/**
 * A plant is locked iff its tier is above the caller's and the caller has
 * never grown it. Grandfathering: once someone has a progress row on a plant
 * it stays theirs to select forever, through any lapse or downgrade. This is a
 * one-way door — it is generous and correct, and it cannot quietly be taken
 * back later.
 */
export function isPlantLocked(
  plant: { accessTier: AccessTier },
  access: ContentAccess,
  hasProgress: boolean,
): boolean {
  return !opens(access, plant.accessTier) && !hasProgress;
}

/**
 * The caller's content access, from the per-request entitlement accessor.
 * Needs `req.auth` set by an auth preHandler (optionalAuth for public routes);
 * an anonymous caller is FREE.
 */
export async function requestContentAccess(req: FastifyRequest): Promise<ContentAccess> {
  return { tier: (await requestMemberTier(req)) ?? "FREE" };
}

/**
 * Marks a response whose body depends on who is asking. There is no CDN in
 * this stack today, but the iOS URL cache (or any shared cache) would
 * otherwise serve one person's unlocked body to the next caller.
 */
export function markVariesByCaller(reply: FastifyReply): void {
  reply.header("Cache-Control", "no-store");
  // Merged, not overwritten: @fastify/cors may already have set `Vary: Origin`.
  const existing = reply.getHeader("Vary");
  const values = (Array.isArray(existing) ? existing.join(",") : String(existing ?? ""))
    .split(",")
    .map((v) => v.trim())
    .filter(Boolean);
  if (!values.some((v) => v.toLowerCase() === "authorization")) values.push("Authorization");
  reply.header("Vary", values.join(", "));
}
