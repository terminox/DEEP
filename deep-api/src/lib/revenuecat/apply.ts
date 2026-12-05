// Applies RevenueCat truth to the database: webhook events (at-least-once,
// unordered) and server-side refreshes.
//
// Webhook rules, in order:
//   1. Record the event under RevenueCat's own id FIRST. A re-delivery
//      collides on that primary key and is a no-op that still answers 200.
//      (Inside the transaction, a concurrent duplicate blocks on the key until
//      the first commits, then sees it.)
//   2. Sandbox events are recorded but only applied when the sandbox flag is on.
//   3. Resolve the user via app_user_id → aliases → original_app_user_id; each
//      must be an existing User.id. Unknown users are recorded, never 4xx'd —
//      a 4xx makes RevenueCat retry forever; the record is the repair trail.
//   4. Write with a compare-and-set on lastEventAt, so an older event arriving
//      late is recorded as STALE and changes nothing.
//   5. Unknown event types are recorded and answered 200.
//   6. Some events cannot settle a member's tier on their own (see
//      needsReconcile), whether or not their own write won. They are applied
//      as they read, and the member is handed back for a RevenueCat REST
//      re-read, which overwrites that state. Without a REST key the event's
//      own state is what stands.
//   7. A re-read still owed is marked on the event (reconcilePending) inside
//      the same transaction, and cleared only once it succeeds. Until then the
//      webhook answers 5xx, and a redelivery of that event re-runs the re-read
//      instead of being deduped, so a failed re-read is retried by RevenueCat.
import crypto from "node:crypto";
import { Prisma, type RevenueCatEventOutcome, type Subscription } from "@prisma/client";
import { prisma } from "../../prisma.js";
import { ApiError } from "../errors.js";
import { activeTierNow, type EntitlementRow } from "../entitlement.js";
import { stateFromSubscriber, fetchSubscriber } from "./client.js";
import {
  candidateUserIds,
  deriveFromEvent,
  eventTimestamp,
  isDeepUserId,
  type EventClass,
  type RevenueCatEvent,
  type RevenueCatWebhookBody,
  type SubscriptionState,
  type TierEntitlements,
} from "./derive.js";

type Db = Prisma.TransactionClient;

export type ApplyOptions = { entitlements: TierEntitlements; acceptSandbox: boolean };

/** Webhook options: `reconcile` is whether a REST re-read can run (a key is set). */
export type WebhookOptions = ApplyOptions & { reconcile: boolean };

export type ApplyResult = {
  outcome: RevenueCatEventOutcome | "DUPLICATE";
  userId: string | null;
  /**
   * Users whose standing must be re-read from RevenueCat: the receiving side
   * of a transfer, or a member whose event alone cannot settle their tier.
   * When non-empty and `reconcile` was on, the event is marked pending until
   * markReconciled is called.
   */
  refreshUserIds: string[];
};

/**
 * Whether an applied event's own state may misstate the member's tier, so
 * RevenueCat's REST view must decide:
 *   - PRODUCT_CHANGE: an upgrade starts now but a downgrade only at renewal,
 *     and the event does not say which.
 *   - A revocation: another store's subscription may still grant a tier.
 *   - Two different subscriptions (product or store) where the one the
 *     compare-and-set did not keep still grants access: the overwritten row
 *     when the event's write won, or the event's own subscription when it was
 *     stale (an older App Store Premium arriving after a newer Play Supporter).
 *     The newer event is not necessarily the higher tier.
 * Decided whether or not the event's own write won (`written`).
 */
export function needsReconcile(
  event: Pick<RevenueCatEvent, "type">,
  eventClass: EventClass,
  state: SubscriptionState,
  stored: EntitlementRow | null,
  written: boolean,
  now: Date,
): boolean {
  if (event.type === "PRODUCT_CHANGE") return true;
  if (eventClass === "revoke") return true;
  if (!stored) return false;
  if (stored.productId === state.productId && stored.store === state.store) return false;
  return activeTierNow(written ? stored : state, now) !== null;
}

/** The first candidate id that is an existing DEEP user, in candidate order. */
async function resolveUser(db: Db, candidates: string[]): Promise<string | null> {
  const found = await existingUsers(db, candidates);
  return found[0] ?? null;
}

async function existingUsers(db: Db, ids: string[]): Promise<string[]> {
  const candidates = ids.filter(isDeepUserId).map((s) => s.toLowerCase());
  if (candidates.length === 0) return [];
  const rows = await db.user.findMany({ where: { id: { in: candidates } }, select: { id: true } });
  const present = new Set(rows.map((r) => r.id));
  return [...new Set(candidates.filter((id) => present.has(id)))];
}

// Prisma's raw Date binding is timestamptz; the columns are UTC timestamps
// without a zone (Prisma's DateTime), so convert explicitly rather than lean
// on the session time zone.
function ts(d: Date | null): Prisma.Sql {
  return Prisma.sql`(${d ? d.toISOString() : null}::timestamptz AT TIME ZONE 'UTC')`;
}

/**
 * Upsert the user's row from `state`, but only if `at` is newer than the event
 * that last wrote it. One statement, so two deliveries racing for the same
 * user cannot both win. Returns whether the row was written.
 */
async function compareAndSet(
  db: Db,
  userId: string,
  s: SubscriptionState,
  at: Date,
): Promise<boolean> {
  const written = await db.$executeRaw`
    INSERT INTO "subscriptions" (
      "id", "userId", "entitlementId", "tier", "productId", "store", "environment", "periodType",
      "expiresAt", "gracePeriodExpiresAt", "willRenew", "billingIssueDetectedAt",
      "unsubscribedAt", "revokedAt", "lastEventAt", "createdAt", "updatedAt"
    ) VALUES (
      ${crypto.randomUUID()}, ${userId}, ${s.entitlementId}, ${s.tier}::"MembershipTier",
      ${s.productId}, ${s.store},
      ${s.environment}, ${s.periodType}, ${ts(s.expiresAt)}, ${ts(s.gracePeriodExpiresAt)},
      ${s.willRenew}, ${ts(s.billingIssueDetectedAt)}, ${ts(s.unsubscribedAt)},
      ${ts(s.revokedAt)}, ${ts(at)}, NOW() AT TIME ZONE 'UTC', NOW() AT TIME ZONE 'UTC'
    )
    ON CONFLICT ("userId") DO UPDATE SET
      "entitlementId" = EXCLUDED."entitlementId",
      "tier" = EXCLUDED."tier",
      "productId" = EXCLUDED."productId",
      "store" = EXCLUDED."store",
      "environment" = EXCLUDED."environment",
      "periodType" = EXCLUDED."periodType",
      "expiresAt" = EXCLUDED."expiresAt",
      "gracePeriodExpiresAt" = EXCLUDED."gracePeriodExpiresAt",
      "willRenew" = EXCLUDED."willRenew",
      "billingIssueDetectedAt" = EXCLUDED."billingIssueDetectedAt",
      "unsubscribedAt" = EXCLUDED."unsubscribedAt",
      "revokedAt" = EXCLUDED."revokedAt",
      "lastEventAt" = EXCLUDED."lastEventAt",
      "updatedAt" = EXCLUDED."updatedAt"
    WHERE "subscriptions"."lastEventAt" < EXCLUDED."lastEventAt"`;
  return written > 0;
}

/** Revoke access on rows older than `at` (the losing side of a transfer). */
async function revokeIfOlder(db: Db, userIds: string[], at: Date): Promise<number> {
  if (userIds.length === 0) return 0;
  const { count } = await db.subscription.updateMany({
    where: { userId: { in: userIds }, lastEventAt: { lt: at } },
    data: { revokedAt: at, willRenew: false, lastEventAt: at },
  });
  return count;
}

export async function applyWebhookEvent(
  body: RevenueCatWebhookBody,
  opts: WebhookOptions,
): Promise<ApplyResult> {
  const event = body.event;
  const at = eventTimestamp(event);
  const environment = event.environment ?? "PRODUCTION";
  const derivation = deriveFromEvent(event, opts.entitlements);

  return prisma.$transaction(async (tx) => {
    // 1. Record first — the primary key is the idempotency key.
    const { count } = await tx.revenueCatEvent.createMany({
      data: [
        {
          id: event.id,
          type: event.type,
          environment,
          appUserId: event.app_user_id ?? "",
          eventAt: at,
          payload: body as unknown as Prisma.InputJsonValue,
          outcome: "APPLIED", // provisional; settled below
        },
      ],
      skipDuplicates: true,
    });
    if (count === 0) {
      // A redelivery. Normally a no-op, but if this event's re-read never
      // finished, hand its members back so the caller re-runs it.
      const seen = await tx.revenueCatEvent.findUnique({
        where: { id: event.id },
        select: { reconcilePending: true, userId: true },
      });
      if (!seen?.reconcilePending) return { outcome: "DUPLICATE", userId: null, refreshUserIds: [] };
      const owed =
        derivation.kind === "transfer"
          ? await existingUsers(tx, derivation.to)
          : seen.userId
            ? [seen.userId]
            : [];
      return { outcome: "DUPLICATE", userId: seen.userId, refreshUserIds: owed };
    }

    let outcome: RevenueCatEventOutcome;
    let userId: string | null;
    let refreshUserIds: string[] = [];

    if (derivation.kind === "transfer") {
      const from = await existingUsers(tx, derivation.from);
      const to = await existingUsers(tx, derivation.to);
      userId = to[0] ?? from[0] ?? null;
      if (!userId) {
        outcome = "UNKNOWN_USER";
      } else if (environment === "SANDBOX" && !opts.acceptSandbox) {
        outcome = "SANDBOX_IGNORED";
      } else {
        await revokeIfOlder(tx, from, at);
        refreshUserIds = to;
        outcome = "APPLIED";
      }
    } else {
      userId = await resolveUser(tx, candidateUserIds(event));
      if (environment === "SANDBOX" && !opts.acceptSandbox) outcome = "SANDBOX_IGNORED";
      else if (derivation.kind === "unknown") outcome = "UNRECOGNISED";
      else if (derivation.kind === "irrelevant") outcome = "IRRELEVANT";
      else if (!userId) outcome = "UNKNOWN_USER";
      else {
        const stored = await tx.subscription.findUnique({ where: { userId } });
        const written = await compareAndSet(tx, userId, derivation.state, at);
        outcome = written ? "APPLIED" : "STALE";
        if (needsReconcile(event, derivation.eventClass, derivation.state, stored, written, new Date())) {
          refreshUserIds = [userId];
        }
      }
    }

    const reconcilePending = opts.reconcile && refreshUserIds.length > 0;
    await tx.revenueCatEvent.update({
      where: { id: event.id },
      data: { outcome, userId, reconcilePending },
    });
    return { outcome, userId, refreshUserIds };
  });
}

/** The event's REST re-read finished: a redelivery is a plain duplicate again. */
export async function markReconciled(eventId: string): Promise<void> {
  await prisma.revenueCatEvent.update({ where: { id: eventId }, data: { reconcilePending: false } });
}

export type RefreshOptions = ApplyOptions & { secretKey: string; now?: Date };

/** How many times a refresh re-reads after losing a race before giving up. */
const REFRESH_ATTEMPTS = 3;

/**
 * Re-read a user's standing from RevenueCat's REST API and rewrite their row.
 * The REST view is fresher than any event so far, so lastEventAt moves to now
 * (never backwards). The write is conditional on the row being exactly as read
 * before the REST call: a webhook or another refresh that landed meanwhile
 * (a refund, say) wins, and this refresh starts over from the new row and a
 * new REST read. Throws a 503 after REFRESH_ATTEMPTS lost races.
 * Returns the row as it now stands, or null when there is none.
 */
export async function refreshSubscription(
  userId: string,
  opts: RefreshOptions,
): Promise<Subscription | null> {
  for (let attempt = 0; attempt < REFRESH_ATTEMPTS; attempt++) {
    const before = await prisma.subscription.findUnique({ where: { userId } });
    const subscriber = await fetchSubscriber(userId, opts.secretKey);
    const now = opts.now ?? new Date();
    // Same gate as the webhook: a sandbox purchase grants nothing once sandbox
    // acceptance is off.
    const state = stateFromSubscriber(subscriber, opts.entitlements, now, opts.acceptSandbox);
    const row = await writeIfUnchanged(userId, before, state, now);
    if (row !== CONFLICT) return row;
  }
  throw new ApiError(503, "revenuecat_conflict", "The membership changed while it was being refreshed");
}

const CONFLICT = Symbol("conflict");

/**
 * Write `state` over the row only if it is still `before` (same updatedAt and
 * lastEventAt; no row stays no row). CONFLICT when something else wrote first.
 */
async function writeIfUnchanged(
  userId: string,
  before: Subscription | null,
  state: SubscriptionState | null,
  now: Date,
): Promise<Subscription | null | typeof CONFLICT> {
  if (!before) {
    // RevenueCat holds neither entitlement and we kept nothing: nothing to do.
    if (!state) return null;
    try {
      return await prisma.subscription.create({ data: { userId, ...state, lastEventAt: now } });
    } catch (e) {
      // A webhook inserted the row after we looked.
      if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === "P2002") return CONFLICT;
      throw e;
    }
  }
  // RevenueCat holds neither entitlement and the row is already revoked: it
  // says nothing new, so leave the row (and its lastEventAt) alone.
  if (!state && before.revokedAt) return before;
  const lastEventAt = before.lastEventAt > now ? before.lastEventAt : now;
  const unchanged = { userId, updatedAt: before.updatedAt, lastEventAt: before.lastEventAt };
  // RevenueCat holds neither entitlement: any row we kept no longer stands.
  const data = state
    ? { ...state, lastEventAt }
    : { revokedAt: before.revokedAt ?? now, willRenew: false, lastEventAt };
  const { count } = await prisma.subscription.updateMany({ where: unchanged, data });
  if (count === 0) return CONFLICT;
  return prisma.subscription.findUnique({ where: { userId } });
}
