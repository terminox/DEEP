-- A webhook whose RevenueCat REST re-read has not finished stays marked, so the
-- webhook answers 5xx and a redelivery re-runs the re-read instead of being
-- deduped (src/lib/revenuecat/apply.ts, rule 7). Additive with a default, so the
-- previous API revision keeps inserting events during deploy.
ALTER TABLE "revenuecat_events" ADD COLUMN "reconcilePending" BOOLEAN NOT NULL DEFAULT false;
