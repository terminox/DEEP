// Server-side read of a customer's standing from RevenueCat's REST API — the
// only way deep-api learns entitlement facts outside a webhook. The client app
// can ask for a refresh, but never supplies the facts itself.
//
// GET https://api.revenuecat.com/v1/subscribers/{app_user_id}
// https://www.revenuecat.com/docs/api-v1#tag/customers
import type { MembershipTier } from "@prisma/client";
import { ApiError } from "../errors.js";
import { activeTierNow } from "../entitlement.js";
import { canonicalProductId, type SubscriptionState, type TierEntitlements } from "./derive.js";

const API_BASE = "https://api.revenuecat.com/v1";
const TIMEOUT_MS = 8_000;

type RestEntitlement = {
  expires_date?: string | null;
  grace_period_expires_date?: string | null;
  product_identifier?: string | null;
  purchase_date?: string | null;
};

type RestSubscription = {
  expires_date?: string | null;
  grace_period_expires_date?: string | null;
  period_type?: string | null;
  store?: string | null;
  is_sandbox?: boolean | null;
  unsubscribe_detected_at?: string | null;
  billing_issues_detected_at?: string | null;
  refunded_at?: string | null;
};

type RestNonSubscription = { store?: string | null; is_sandbox?: boolean | null };

export type RestSubscriber = {
  entitlements?: Record<string, RestEntitlement>;
  subscriptions?: Record<string, RestSubscription>;
  non_subscriptions?: Record<string, RestNonSubscription[]>;
};

function isoDate(s: string | null | undefined): Date | null {
  if (!s) return null;
  const d = new Date(s);
  return Number.isNaN(d.getTime()) ? null : d;
}

/** One entitlement of the subscriber as a state; null when never granted. */
function entitlementState(
  subscriber: RestSubscriber,
  entitlementId: string,
  tier: MembershipTier,
  now: Date,
): SubscriptionState | null {
  const ent = subscriber.entitlements?.[entitlementId];
  if (!ent) return null;
  const reported = ent.product_identifier ?? "unknown";
  const productId = canonicalProductId(reported);
  // Play subscriptions may be keyed with or without their base plan.
  const sub = subscriber.subscriptions?.[reported] ?? subscriber.subscriptions?.[productId];
  const oneOff = (subscriber.non_subscriptions?.[reported] ?? subscriber.non_subscriptions?.[productId])?.at(-1);

  const expiresAt = isoDate(ent.expires_date ?? sub?.expires_date);
  const refundedAt = isoDate(sub?.refunded_at);
  const unsubscribedAt = isoDate(sub?.unsubscribe_detected_at);
  const sandbox = sub?.is_sandbox ?? oneOff?.is_sandbox ?? false;

  return {
    entitlementId,
    tier,
    productId,
    // REST v1 reports lowercase ("app_store", "trial"); webhooks uppercase.
    store: (sub?.store ?? oneOff?.store ?? "unknown").toUpperCase(),
    environment: sandbox ? "SANDBOX" : "PRODUCTION",
    periodType: (sub?.period_type ?? "normal").toUpperCase(),
    expiresAt,
    gracePeriodExpiresAt: isoDate(ent.grace_period_expires_date ?? sub?.grace_period_expires_date),
    // The renewal slack (entitlement.ts) covers a RENEWAL webhook landing just
    // after the paid-through date. RevenueCat's own view needs none: an expiry
    // already past is a lapse, not a renewal in flight, so it never renews and
    // a re-read (after an EXPIRATION, say) cannot revive access for the slack.
    willRenew:
      Boolean(sub) && expiresAt !== null && expiresAt > now && !unsubscribedAt && !refundedAt,
    billingIssueDetectedAt: isoDate(sub?.billing_issues_detected_at),
    unsubscribedAt,
    revokedAt: refundedAt ? (refundedAt <= now ? refundedAt : now) : null,
  };
}

/** When a lapsed state stopped granting, for picking the most recent one. */
function endedAt(s: SubscriptionState): number {
  if (s.revokedAt) return s.revokedAt.getTime();
  return Math.max(s.expiresAt?.getTime() ?? 0, s.gracePeriodExpiresAt?.getTime() ?? 0);
}

/**
 * Map a REST subscriber onto the same state shape the webhook path derives:
 * the subscription behind the highest tier active at `now` (Premium before
 * Supporter). When none is active, the one that lapsed last, so the row
 * records what ended. Null when RevenueCat has never granted either
 * entitlement. Sandbox grants count only when `acceptSandbox`.
 * Pure — `now` stamps a refund whose date RevenueCat did not report.
 */
export function stateFromSubscriber(
  subscriber: RestSubscriber,
  entitlements: TierEntitlements,
  now: Date,
  acceptSandbox = true,
): SubscriptionState | null {
  const states = [
    entitlementState(subscriber, entitlements.premium, "PREMIUM", now),
    entitlementState(subscriber, entitlements.supporter, "SUPPORTER", now),
  ].filter((s): s is SubscriptionState => s !== null)
    .filter((s) => acceptSandbox || s.environment !== "SANDBOX");
  const active = states.find((s) => activeTierNow(s, now) !== null);
  if (active) return active;
  return states.reduce<SubscriptionState | null>(
    (latest, s) => (latest === null || endedAt(s) > endedAt(latest) ? s : latest),
    null,
  );
}

/** Fetch a customer from RevenueCat. Throws a 502 ApiError on any failure. */
export async function fetchSubscriber(appUserId: string, secretKey: string): Promise<RestSubscriber> {
  let res: Response;
  try {
    res = await fetch(`${API_BASE}/subscribers/${encodeURIComponent(appUserId)}`, {
      headers: { Authorization: `Bearer ${secretKey}`, Accept: "application/json" },
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
  } catch {
    throw new ApiError(502, "revenuecat_unavailable", "Could not reach RevenueCat");
  }
  if (!res.ok) {
    throw new ApiError(502, "revenuecat_unavailable", `RevenueCat answered ${res.status}`);
  }
  const body = (await res.json()) as { subscriber?: RestSubscriber };
  return body.subscriber ?? {};
}
