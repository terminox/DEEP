# DEEP subscriptions: DEEP Premium and DEEP Supporter

These product ids are hard-coded in the app (`DeepProduct`), in `Deep.storekit`, in RevenueCat and on Google Play. **An App Store Connect product id can never be reused**, so type them exactly.

## Tiers

Content is marked Free, Supporter or Premium in the admin.

- **DEEP Supporter** unlocks content marked Supporter.
- **DEEP Premium** unlocks content marked Supporter and content marked Premium.

In RevenueCat every product grants the `deep_supporter` entitlement, and only the two Premium products also grant `deep_premium`. The app and deep-api read the member's tier as: Premium if `deep_premium` is active, else Supporter if `deep_supporter` is active.

## Subscription group

All three products share one group, so moving between them is an upgrade or a downgrade, never a second subscription.

| Field | Value |
|---|---|
| Reference name | DEEP Premium |
| Display name (en-US) | DEEP Premium |
| Display name (th) | DEEP Premium |
| App name shown on the receipt | DEEP |

## Products

| | Premium monthly | Premium yearly | Supporter monthly |
|---|---|---|---|
| Product ID | `deep.pro.monthly` | `deep.pro.yearly` | `deep.supporter.monthly` |
| Play base plan | `monthly` | `yearly` | `monthly` |
| Reference name | DEEP Premium Monthly | DEEP Premium Yearly | DEEP Supporter Monthly |
| Duration | 1 month | 1 year | 1 month |
| Group level | 1 | 1 | 2 (below Premium) |
| Price (USD base) | $7.99 | $59.99 | $2.99 |
| Thailand, App Store | ฿299 | ฿1,990 | ฿99 |
| Thailand, Google Play | ฿300 | ฿2,000 | ฿100 |
| Introductory offer | none | **Free trial, 1 week**, new subscribers, every territory | none |
| Family Sharing | Off | Off | Off |
| Display name (en-US) | DEEP Premium Monthly | DEEP Premium Yearly | DEEP Supporter |
| Description (en-US, ≤45) | Every sound and exclusive plants, monthly | Every sound and exclusive plants, yearly | Supporter sounds and plants, monthly |
| Display name (th) | DEEP Premium รายเดือน | DEEP Premium รายปี | DEEP Supporter |
| Description (th, ≤45) | ทุกเสียงและต้นไม้พิเศษ จ่ายรายเดือน | ทุกเสียงและต้นไม้พิเศษ จ่ายรายปี | เสียงและต้นไม้สำหรับ Supporter รายเดือน |

On the App Store, other territories follow Apple's equalization of the USD price: $7.99 comes out at exactly ฿299 and $2.99 at ฿99. Google Play only accepts round THB prices, so it charges ฿300 and ฿100. The apps always show the store's own price string, so nothing in the code changes when a price does.

Price history: Premium monthly was $9.99 (฿399 App Store, ฿400 Play) until 2026-12-06. Apple moves existing subscribers to a lower price on their own. Google Play keeps existing subscribers on their old price until someone migrates them in Play Console (Monetize → Subscriptions → base plan → legacy price cohorts).

The onboarding paywall only says "free for seven days" when a 7-day trial is on offer. If the trial length changes, change that line too.

## Review information (per product)

- **Screenshot:** `screenshots/paywall/en-US.png`, the paywall showing the plans.
- **Review notes (Premium):**
  ```
  Unlocks every sound in the library and exclusive plants for the Mind Garden.
  To reach it: You → Settings → Upgrade to DEEP Premium, or tap a locked sound in the Sounds tab.
  Demo account in the app's App Review Information.
  ```
- **Review notes (Supporter):**
  ```
  Unlocks the sounds and Mind Garden plants marked for Supporters. DEEP Premium (same group, higher level) unlocks those plus everything else.
  To reach it: You → Settings → Upgrade, or tap a locked Supporter sound in the Sounds tab.
  Demo account in the app's App Review Information.
  ```

A new product must be submitted **with an app version**. Add it under the version's "In-App Purchases and Subscriptions" section before pressing Submit for Review. `deep.supporter.monthly` goes out with the first version that ships the Supporter tier.

## RevenueCat

- Project `proj71f6cc27`. Apps: DEEP iOS `app7a402d1e0e`, DEEP Android `app3e1b2c635a`, Test Store `appf0f04b9612`.
- Entitlements: `deep_premium` on the Premium products, `deep_supporter` on every product.
- Offering `default`: packages `$rc_monthly` (Premium monthly), `$rc_annual` (Premium yearly) and the custom package `supporter`.
- The Test Store charges USD only, and an existing Test Store price can't be edited, so its Premium monthly still reads $9.99. Only dev builds use the Test Store.
- RevenueCat's Play service account can read products but not edit them (it has no "Manage store presence"), so Play prices are changed in Play Console.
