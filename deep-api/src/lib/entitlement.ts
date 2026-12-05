// DEEP membership: the one place that answers "which tier is this person on
// right now" (DEEP Supporter or DEEP Premium), and the wire shape the app reads
// it from.
//
// `activeTierNow` is the ONLY membership predicate. Every route that gates on a
// tier goes through it (usually via `requestSubscription` below), never by
// reading Subscription columns itself.
//
// It reads the real wall clock. It must never use pauseSchedule's resolveNow():
// that is the dev time-travel clock, and a clock anyone can move on a dev
// server must not be able to mint a membership.
import type { FastifyRequest } from "fastify";
import type { MembershipTier, Subscription } from "@prisma/client";
import { prisma } from "../prisma.js";

/** The columns the membership question depends on (a whole row satisfies it). */
export type EntitlementRow = Pick<
  Subscription,
  | "tier"
  | "productId"
  | "store"
  | "periodType"
  | "expiresAt"
  | "gracePeriodExpiresAt"
  | "willRenew"
  | "revokedAt"
>;

/**
 * Grace after expiry while the subscription is set to renew, so a renewal
 * webhook that lands a little late does not briefly lock out a paying member.
 * Never applied to a cancelled subscription — that one ends exactly on time.
 */
export const RENEWAL_SLACK_MS = 60 * 60 * 1000;

/** When access ends, or null for a non-expiring grant. Ignores revocation. */
function accessEndsAt(sub: EntitlementRow): Date | null {
  if (sub.expiresAt === null) return null;
  let end = sub.expiresAt.getTime();
  // A billing grace period keeps access past the paid-through date.
  if (sub.gracePeriodExpiresAt && sub.gracePeriodExpiresAt.getTime() > end) {
    end = sub.gracePeriodExpiresAt.getTime();
  }
  if (sub.willRenew) end += RENEWAL_SLACK_MS;
  return new Date(end);
}

/** The tier the row grants right now, or null once it no longer grants one. */
export function activeTierNow(
  sub: EntitlementRow | null | undefined,
  now: Date = new Date(),
): MembershipTier | null {
  if (!sub) return null;
  // A refund (or other revocation) beats any expiry still in the future.
  if (sub.revokedAt) return null;
  const end = accessEndsAt(sub);
  if (end !== null && now.getTime() >= end.getTime()) return null;
  return sub.tier;
}

export type EntitlementPayload = {
  /**
   * DEEP Premium is active. Store builds that predate DEEP Supporter read this
   * as "unlock everything", so a Supporter member is never `active`.
   */
  active: boolean;
  /** The highest active tier; null when none. Describes the fields below. */
  tier: MembershipTier | null;
  productId: string | null;
  expiresAt: string | null;
  willRenew: boolean;
  /** NORMAL | TRIAL | INTRO | … — lets the app say "Trial". */
  periodType: string | null;
  inGracePeriod: boolean;
  /** APP_STORE | PLAY_STORE | PROMOTIONAL | … — decides "manage in the App Store". */
  store: string | null;
};

/**
 * The `entitlement` key sent beside `user`. A user with no subscription gets an
 * inactive object, never a missing key.
 */
export function serializeEntitlement(
  sub: EntitlementRow | null | undefined,
  now: Date = new Date(),
): EntitlementPayload {
  if (!sub) {
    return {
      active: false,
      tier: null,
      productId: null,
      expiresAt: null,
      willRenew: false,
      periodType: null,
      inGracePeriod: false,
      store: null,
    };
  }
  const tier = activeTierNow(sub, now);
  return {
    active: tier === "PREMIUM",
    tier,
    productId: sub.productId,
    expiresAt: sub.expiresAt?.toISOString() ?? null,
    willRenew: sub.revokedAt ? false : sub.willRenew,
    periodType: sub.periodType,
    inGracePeriod:
      tier !== null &&
      sub.gracePeriodExpiresAt !== null &&
      sub.gracePeriodExpiresAt.getTime() > now.getTime(),
    store: sub.store,
  };
}

// ---- Per-request accessor ---------------------------------------------------

const perRequest = new WeakMap<FastifyRequest, Map<string, Promise<Subscription | null>>>();

/**
 * The caller's Subscription row, loaded at most once per request however many
 * handlers/hooks ask. Defaults to the authenticated user.
 */
export function requestSubscription(
  req: FastifyRequest,
  userId: string | undefined = req.auth?.sub,
): Promise<Subscription | null> {
  if (!userId) return Promise.resolve(null);
  let byUser = perRequest.get(req);
  if (!byUser) {
    byUser = new Map();
    perRequest.set(req, byUser);
  }
  let pending = byUser.get(userId);
  if (!pending) {
    pending = prisma.subscription.findUnique({ where: { userId } });
    byUser.set(userId, pending);
  }
  return pending;
}

/** Forget a memoized row after this request rewrote it. */
export function forgetRequestSubscription(req: FastifyRequest): void {
  perRequest.delete(req);
}

/** The caller's tier right now (real clock); null for a non-member. */
export async function requestMemberTier(req: FastifyRequest): Promise<MembershipTier | null> {
  return activeTierNow(await requestSubscription(req));
}

/** The `entitlement` payload for a user, through the per-request accessor. */
export async function requestEntitlement(
  req: FastifyRequest,
  userId?: string,
): Promise<EntitlementPayload> {
  return serializeEntitlement(await requestSubscription(req, userId));
}
