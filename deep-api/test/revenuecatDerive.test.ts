import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import {
  candidateUserIds,
  classifyEvent,
  deriveFromEvent,
  eventTimestamp,
  type RevenueCatWebhookBody,
  type SubscriptionState,
} from "../src/lib/revenuecat/derive.js";
import { stateFromSubscriber, type RestSubscriber } from "../src/lib/revenuecat/client.js";
import { needsReconcile } from "../src/lib/revenuecat/apply.js";
import { activeTierNow } from "../src/lib/entitlement.js";

// State derivation over RevenueCat webhook payloads shaped like the documented
// event format (test/fixtures/revenuecat/*.json).

const ENTITLEMENT = "deep_premium";
const ENTITLEMENTS = { premium: ENTITLEMENT, supporter: "deep_supporter" };
const grants = (state: SubscriptionState, now: Date) => activeTierNow(state, now) !== null;
const USER = "6f1c2b9e-3d4a-4f5b-8c7d-1e2f3a4b5c6d";
const OTHER = "0b8e4c2a-6d1f-4a3e-9b7c-5e2d8f1a4c6b";

function fixture(name: string): RevenueCatWebhookBody {
  const url = new URL(`./fixtures/revenuecat/${name}.json`, import.meta.url);
  return JSON.parse(fs.readFileSync(url, "utf8"));
}

function stateOf(name: string): { eventClass: "grant" | "metadata" | "revoke"; state: SubscriptionState } {
  const d = deriveFromEvent(fixture(name).event, ENTITLEMENTS);
  assert.equal(d.kind, "state", `${name} derives a state`);
  if (d.kind !== "state") throw new Error("unreachable");
  return d;
}

const NOV_1 = new Date("2026-11-01T00:00:00Z");

test("INITIAL_PURCHASE (trial) grants until the payload's expiry", () => {
  const { eventClass, state } = stateOf("initial_purchase");
  assert.equal(eventClass, "grant");
  assert.deepEqual(state, {
    entitlementId: ENTITLEMENT,
    tier: "PREMIUM",
    productId: "deep.pro.monthly",
    store: "APP_STORE",
    environment: "PRODUCTION",
    periodType: "TRIAL",
    expiresAt: new Date(1788825600000),
    gracePeriodExpiresAt: null,
    willRenew: true,
    billingIssueDetectedAt: null,
    unsubscribedAt: null,
    revokedAt: null,
  });
  assert.equal(eventTimestamp(fixture("initial_purchase").event).getTime(), 1788220801234);
});

test("RENEWAL extends to the new period and clears any earlier trouble", () => {
  const { eventClass, state } = stateOf("renewal");
  assert.equal(eventClass, "grant");
  assert.equal(state.periodType, "NORMAL");
  assert.equal(state.expiresAt?.toISOString(), NOV_1.toISOString());
  assert.equal(state.willRenew, true);
  assert.equal(state.revokedAt, null);
  assert.equal(state.billingIssueDetectedAt, null);
});

test("CANCELLATION (unsubscribe) is metadata: access runs to expiry, then stops", () => {
  const { eventClass, state } = stateOf("cancellation");
  assert.equal(eventClass, "metadata");
  assert.equal(state.willRenew, false);
  assert.equal(state.unsubscribedAt?.getTime(), 1791072000000);
  assert.equal(state.revokedAt, null);
  assert.equal(grants(state, new Date(NOV_1.getTime() - 1000)), true);
  assert.equal(grants(state, new Date(NOV_1.getTime() + 1000)), false, "no slack once cancelled");
});

test("a refund CANCELLATION (CUSTOMER_SUPPORT) revokes immediately", () => {
  const { eventClass, state } = stateOf("refund");
  assert.equal(eventClass, "revoke");
  assert.equal(state.revokedAt?.getTime(), 1791417600000);
  assert.equal(state.willRenew, false);
  // The payload still names a future expiry; revocation beats it.
  assert.equal(grants(state, new Date(1791417600000 + 1000)), false);
});

test("EXPIRATION revokes", () => {
  const { eventClass, state } = stateOf("expiration");
  assert.equal(eventClass, "revoke");
  assert.ok(state.revokedAt);
  assert.equal(grants(state, new Date(1793491260000)), false);
});

test("BILLING_ISSUE keeps access through the grace period", () => {
  const { eventClass, state } = stateOf("billing_issue");
  assert.equal(eventClass, "metadata");
  assert.equal(state.billingIssueDetectedAt?.getTime(), 1793491300000);
  assert.equal(state.gracePeriodExpiresAt?.getTime(), 1794873600000);
  assert.equal(grants(state, new Date(1794873600000 - 1000)), true, "inside grace");
  assert.equal(
    grants(state, new Date(1794873600000 + 2 * 3600 * 1000)),
    false,
    "past grace (and slack)",
  );
});

test("PRODUCT_CHANGE keeps access on the current product, never the announced one", () => {
  // A downgrade only starts at renewal, so new_product_id is not yet true.
  const { eventClass, state } = stateOf("product_change");
  assert.equal(eventClass, "metadata");
  assert.equal(state.productId, "deep.pro.monthly");
  assert.equal(state.willRenew, true);
});

test("TRANSFER carries both sides, no product data", () => {
  const d = deriveFromEvent(fixture("transfer").event, ENTITLEMENTS);
  assert.deepEqual(d, {
    kind: "transfer",
    from: [USER, "$RCAnonymousID:8069238d6049ce87cc529853916d624c"],
    to: [OTHER],
  });
});

test("an invented future event type is unknown, not an error", () => {
  const body = fixture("future_thing");
  assert.equal(classifyEvent(body.event), "unknown");
  assert.deepEqual(deriveFromEvent(body.event, ENTITLEMENTS), { kind: "unknown" });
});

test("events for another entitlement, and dashboard TEST events, are irrelevant", () => {
  const other = { ...fixture("renewal").event, entitlement_ids: ["something_else"] };
  assert.deepEqual(deriveFromEvent(other, ENTITLEMENTS), { kind: "irrelevant" });
  const unmapped = { ...fixture("renewal").event, entitlement_ids: null };
  assert.deepEqual(deriveFromEvent(unmapped, ENTITLEMENTS), { kind: "irrelevant" });
  const testEvent = { ...fixture("renewal").event, type: "TEST" };
  assert.deepEqual(deriveFromEvent(testEvent, ENTITLEMENTS), { kind: "irrelevant" });
});

test("a subscription event with no expiry is never read as a lifetime grant", () => {
  const broken = { ...fixture("renewal").event, expiration_at_ms: null };
  assert.deepEqual(deriveFromEvent(broken, ENTITLEMENTS), { kind: "unknown" });
  const lifetime = {
    ...fixture("initial_purchase").event,
    type: "NON_RENEWING_PURCHASE",
    expiration_at_ms: null,
  };
  const d = deriveFromEvent(lifetime, ENTITLEMENTS);
  assert.equal(d.kind, "state");
  if (d.kind === "state") {
    assert.equal(d.state.expiresAt, null);
    assert.equal(d.state.willRenew, false);
  }
});

test("user candidates: app_user_id, aliases, original — uuids only, deduped", () => {
  assert.deepEqual(candidateUserIds(fixture("initial_purchase").event), [USER]);
  assert.deepEqual(
    candidateUserIds({
      id: "x",
      type: "RENEWAL",
      app_user_id: "$RCAnonymousID:abc",
      aliases: [OTHER, "not-a-uuid", USER],
      original_app_user_id: USER,
    }),
    [OTHER, USER],
  );
});

test("REST subscriber maps onto the same state shape", () => {
  const now = new Date("2026-10-10T00:00:00Z");
  const state = stateFromSubscriber(
    {
      entitlements: {
        deep_premium: {
          expires_date: "2026-11-01T00:00:00Z",
          grace_period_expires_date: null,
          product_identifier: "deep.pro.monthly",
          purchase_date: "2026-10-01T00:00:00Z",
        },
      },
      subscriptions: {
        "deep.pro.monthly": {
          expires_date: "2026-11-01T00:00:00Z",
          period_type: "trial",
          store: "app_store",
          is_sandbox: true,
          unsubscribe_detected_at: null,
          billing_issues_detected_at: null,
          refunded_at: null,
        },
      },
    },
    ENTITLEMENTS,
    now,
  );
  assert.deepEqual(state, {
    entitlementId: ENTITLEMENT,
    tier: "PREMIUM",
    productId: "deep.pro.monthly",
    store: "APP_STORE",
    environment: "SANDBOX",
    periodType: "TRIAL",
    expiresAt: NOV_1,
    gracePeriodExpiresAt: null,
    willRenew: true,
    billingIssueDetectedAt: null,
    unsubscribedAt: null,
    revokedAt: null,
  });
  assert.equal(stateFromSubscriber({ entitlements: {} }, ENTITLEMENTS, now), null);
});

// Google Play. RevenueCat names a Play subscription "subscriptionId:basePlanId"
// in webhooks, and REST may key it either way. DEEP stores the bare id.

test("Play INITIAL_PURCHASE (trial) grants like the App Store, under the bare product id", () => {
  const { eventClass, state } = stateOf("play_initial_purchase");
  assert.equal(eventClass, "grant");
  assert.equal(state.productId, "deep.pro.yearly");
  assert.equal(state.store, "PLAY_STORE");
  assert.equal(state.periodType, "TRIAL");
  assert.equal(state.willRenew, true);
  assert.equal(grants(state, new Date(1788220801234)), true);
});

test("Play SUBSCRIPTION_PAUSED stops renewal but keeps the paid period", () => {
  const { eventClass, state } = stateOf("play_paused");
  assert.equal(eventClass, "metadata");
  assert.equal(state.willRenew, false);
  assert.equal(state.revokedAt, null);
  assert.equal(grants(state, new Date(1790812805000)), true);
  assert.equal(grants(state, new Date(1793491200000 + 1000)), false);
});

test("a Play refund revokes immediately", () => {
  const { eventClass, state } = stateOf("play_refund");
  assert.equal(eventClass, "revoke");
  assert.equal(state.store, "PLAY_STORE");
  assert.equal(grants(state, new Date(1791417600000 + 1000)), false);
});

test("REST play_store subscriber matches the webhook's product id, keyed either way", () => {
  const now = new Date("2026-10-10T00:00:00Z");
  const subscription = {
    expires_date: "2026-11-01T00:00:00Z",
    period_type: "normal",
    store: "play_store",
    is_sandbox: true,
    unsubscribe_detected_at: null,
    billing_issues_detected_at: null,
    refunded_at: null,
  };
  for (const [reported, key] of [
    ["deep.pro.yearly", "deep.pro.yearly"],
    ["deep.pro.yearly:yearly", "deep.pro.yearly:yearly"],
    ["deep.pro.yearly:yearly", "deep.pro.yearly"],
  ]) {
    const state = stateFromSubscriber(
      {
        entitlements: { deep_premium: { expires_date: "2026-11-01T00:00:00Z", product_identifier: reported } },
        subscriptions: { [key]: subscription },
      },
      ENTITLEMENTS,
      now,
    );
    const label = `${reported} keyed as ${key}`;
    assert.equal(state?.productId, "deep.pro.yearly", label);
    assert.equal(state?.store, "PLAY_STORE", label);
    assert.equal(state?.environment, "SANDBOX", label);
    assert.equal(state?.willRenew, true, label);
  }
});

// ---- DEEP Supporter ----
//
// Every product carries deep_supporter; Premium products also carry
// deep_premium. The tier comes from the entitlement ids.

test("a Supporter purchase grants SUPPORTER under deep_supporter", () => {
  const { eventClass, state } = stateOf("supporter_initial_purchase");
  assert.equal(eventClass, "grant");
  assert.equal(state.tier, "SUPPORTER");
  assert.equal(state.entitlementId, "deep_supporter");
  assert.equal(state.productId, "deep.supporter.monthly");
  assert.equal(state.periodType, "NORMAL");
  assert.equal(state.willRenew, true);
});

test("a Premium purchase carrying both entitlements is PREMIUM", () => {
  const { state } = stateOf("premium_initial_purchase");
  assert.equal(state.tier, "PREMIUM");
  assert.equal(state.entitlementId, "deep_premium");
  assert.equal(state.productId, "deep.pro.yearly");
});

test("legacy payloads naming only deep_premium stay PREMIUM", () => {
  // The array form, from before deep_supporter was attached to Premium.
  assert.equal(stateOf("renewal").state.tier, "PREMIUM");
  // The deprecated single-entitlement field.
  const { state } = stateOf("legacy_premium_only_renewal");
  assert.equal(state.tier, "PREMIUM");
  assert.equal(state.entitlementId, "deep_premium");
});

test("an upgrade (Supporter -> Premium) waits on RevenueCat, not on new_product_id", () => {
  const event = fixture("supporter_upgrade").event;
  const { eventClass, state } = stateOf("supporter_upgrade");
  assert.equal(state.productId, "deep.supporter.monthly", "the event alone does not upgrade");
  assert.equal(state.tier, "SUPPORTER");
  assert.equal(needsReconcile(event, eventClass, state, null, true, new Date(0)), true);
});

test("a downgrade (Premium -> Supporter) keeps Premium until RevenueCat says otherwise", () => {
  const event = fixture("premium_downgrade").event;
  const { eventClass, state } = stateOf("premium_downgrade");
  assert.equal(state.productId, "deep.pro.monthly");
  assert.equal(state.tier, "PREMIUM");
  assert.equal(grants(state, new Date(1791417600000)), true);
  assert.equal(needsReconcile(event, eventClass, state, null, true, new Date(0)), true);
});

test("two stores at once: an event for the other subscription is reconciled", () => {
  const premium = stateOf("cross_store_app_store_premium_renewal").state;
  const play = fixture("cross_store_play_supporter_renewal").event;
  const { eventClass, state } = stateOf("cross_store_play_supporter_renewal");
  assert.equal(state.tier, "SUPPORTER");
  assert.equal(state.productId, "deep.supporter.monthly", "Play base plan dropped");
  assert.equal(state.store, "PLAY_STORE");

  const during = new Date(1791417700000);
  assert.equal(grants(premium, during), true, "the App Store row is still active");
  assert.equal(needsReconcile(play, eventClass, state, premium, true, during), true);

  // The same subscription renewing is not a cross-store event.
  const renewal = fixture("cross_store_app_store_premium_renewal").event;
  assert.equal(needsReconcile(renewal, "grant", premium, premium, true, during), false);
  // Neither is one arriving after the other row lapsed, nor a first purchase.
  const lapsed = { ...premium, expiresAt: new Date(during.getTime() - 3 * 3600 * 1000) };
  assert.equal(needsReconcile(play, eventClass, state, lapsed, true, during), false);
  assert.equal(needsReconcile(play, eventClass, state, null, true, during), false);
});

test("out of order: a stale event for another, still-active subscription is reconciled", () => {
  // The newer Play Supporter renewal was written first; the older App Store
  // Premium event loses the compare-and-set but is the higher, running tier.
  const play = stateOf("cross_store_play_supporter_renewal").state;
  const ios = fixture("cross_store_app_store_premium_renewal").event;
  const { eventClass, state } = stateOf("cross_store_app_store_premium_renewal");
  const during = new Date(1791417700000);
  assert.equal(grants(state, during), true, "the stale event's subscription still runs");
  assert.equal(needsReconcile(ios, eventClass, state, play, false, during), true);
  // A stale event for the stored subscription itself is a plain no-op...
  assert.equal(needsReconcile(ios, eventClass, state, state, false, during), false);
  // ...and so is a stale one for another subscription that has already lapsed.
  const lapsed = { ...state, expiresAt: new Date(during.getTime() - 3 * 3600 * 1000) };
  assert.equal(needsReconcile(ios, eventClass, lapsed, play, false, during), false);
});

test("a revocation is reconciled: another store may still grant a tier", () => {
  const { eventClass, state } = stateOf("expiration");
  assert.equal(needsReconcile(fixture("expiration").event, eventClass, state, null, true, new Date(0)), true);
});

// REST: the highest active tier wins; else the one that lapsed last.

const NOW = new Date("2026-10-10T00:00:00Z");
const day = (n: number) => new Date(NOW.getTime() + n * 24 * 3600 * 1000).toISOString();
function restSub(store: string, expires: string, sandbox = false) {
  return {
    expires_date: expires,
    period_type: "normal",
    store,
    is_sandbox: sandbox,
    unsubscribe_detected_at: null,
    billing_issues_detected_at: null,
    refunded_at: null,
  };
}
function subscriber(
  premium: { product: string; expires: string; store?: string; sandbox?: boolean } | null,
  supporter: { product: string; expires: string; store?: string; sandbox?: boolean } | null,
): RestSubscriber {
  const s: RestSubscriber = { entitlements: {}, subscriptions: {} };
  for (const [id, e] of [["deep_premium", premium], ["deep_supporter", supporter]] as const) {
    if (!e) continue;
    s.entitlements![id] = { expires_date: e.expires, product_identifier: e.product };
    s.subscriptions![e.product] = restSub(e.store ?? "app_store", e.expires, e.sandbox);
  }
  return s;
}

test("REST: a Premium subscriber is PREMIUM (deep_supporter rides along)", () => {
  const both = subscriber(
    { product: "deep.pro.yearly", expires: day(300) },
    { product: "deep.pro.yearly", expires: day(300) },
  );
  const state = stateFromSubscriber(both, ENTITLEMENTS, NOW);
  assert.equal(state?.tier, "PREMIUM");
  assert.equal(state?.entitlementId, "deep_premium");
});

test("REST: a Supporter-only subscriber is SUPPORTER", () => {
  const state = stateFromSubscriber(
    subscriber(null, { product: "deep.supporter.monthly", expires: day(20) }),
    ENTITLEMENTS,
    NOW,
  );
  assert.equal(state?.tier, "SUPPORTER");
  assert.equal(state?.productId, "deep.supporter.monthly");
});

test("REST: Premium lapsed but Supporter running is SUPPORTER (downgrade took effect)", () => {
  const state = stateFromSubscriber(
    subscriber(
      { product: "deep.pro.monthly", expires: day(-2) },
      { product: "deep.supporter.monthly", expires: day(28) },
    ),
    ENTITLEMENTS,
    NOW,
  );
  assert.equal(state?.tier, "SUPPORTER");
  assert.equal(state?.productId, "deep.supporter.monthly");
});

test("REST: two stores at once keep the higher tier", () => {
  const state = stateFromSubscriber(
    subscriber(
      { product: "deep.pro.yearly", expires: day(200), store: "app_store" },
      { product: "deep.supporter.monthly:monthly", expires: day(25), store: "play_store" },
    ),
    ENTITLEMENTS,
    NOW,
  );
  assert.equal(state?.tier, "PREMIUM");
  assert.equal(state?.store, "APP_STORE");
  assert.equal(state?.productId, "deep.pro.yearly");
});

test("REST: nothing active records the subscription that lapsed last", () => {
  const state = stateFromSubscriber(
    subscriber(
      { product: "deep.pro.monthly", expires: day(-60) },
      { product: "deep.supporter.monthly", expires: day(-3) },
    ),
    ENTITLEMENTS,
    NOW,
  );
  assert.equal(state?.tier, "SUPPORTER");
  assert.equal(activeTierNow(state, NOW), null);
});

test("REST: a sandbox grant counts only while sandbox is accepted", () => {
  const mixed = subscriber(
    { product: "deep.pro.yearly", expires: day(300), sandbox: true },
    { product: "deep.supporter.monthly", expires: day(20) },
  );
  assert.equal(stateFromSubscriber(mixed, ENTITLEMENTS, NOW, true)?.tier, "PREMIUM");
  assert.equal(stateFromSubscriber(mixed, ENTITLEMENTS, NOW, false)?.tier, "SUPPORTER");
  const sandboxOnly = subscriber({ product: "deep.pro.yearly", expires: day(300), sandbox: true }, null);
  assert.equal(stateFromSubscriber(sandboxOnly, ENTITLEMENTS, NOW, false), null);
});

test("REST: an expiry already past never renews, so the slack cannot revive it", () => {
  // Ten minutes after the paid-through date, no unsubscribe or refund stamp:
  // what RevenueCat reports right after an EXPIRATION.
  const tenMinAgo = new Date(NOW.getTime() - 10 * 60 * 1000).toISOString();
  const lapsed = stateFromSubscriber(
    subscriber({ product: "deep.pro.yearly", expires: tenMinAgo }, { product: "deep.pro.yearly", expires: tenMinAgo }),
    ENTITLEMENTS,
    NOW,
  );
  assert.equal(lapsed?.willRenew, false);
  assert.equal(grants(lapsed!, NOW), false, "inside the hour of renewal slack, still no access");
  // A subscription still paid through renews as before.
  const running = stateFromSubscriber(subscriber({ product: "deep.pro.yearly", expires: day(30) }, null), ENTITLEMENTS, NOW);
  assert.equal(running?.willRenew, true);
});
