-- DEEP Supporter: content gets three access levels instead of one premium flag,
-- and a membership row records which tier it grants.

-- CreateEnum
CREATE TYPE "AccessTier" AS ENUM ('FREE', 'SUPPORTER', 'PREMIUM');

-- CreateEnum
CREATE TYPE "MembershipTier" AS ENUM ('SUPPORTER', 'PREMIUM');

-- Everything premium today stays Premium-only. "isPremium" stays for one
-- release: the previous API revision still reads it while this one rolls out.
-- This code never reads it, and writes it as accessTier != FREE so the old
-- revision locks Supporter content too (never unlocks too much). Drop it in
-- the next release.
ALTER TABLE "plants" ADD COLUMN "accessTier" "AccessTier" NOT NULL DEFAULT 'FREE';
UPDATE "plants" SET "accessTier" = 'PREMIUM' WHERE "isPremium";

ALTER TABLE "sound_collections" ADD COLUMN "accessTier" "AccessTier" NOT NULL DEFAULT 'FREE';
UPDATE "sound_collections" SET "accessTier" = 'PREMIUM' WHERE "isPremium";

ALTER TABLE "sound_tracks" ADD COLUMN "accessTier" "AccessTier" NOT NULL DEFAULT 'FREE';
UPDATE "sound_tracks" SET "accessTier" = 'PREMIUM' WHERE "isPremium";

-- Every existing row came from deep_premium, so the default backfills them as
-- PREMIUM. It stays for one release, only for the pre-tier API revision serving
-- during deploy: its upserts name no tier, and Postgres checks NOT NULL before
-- ON CONFLICT, so without a default every one of its writes would fail. It only
-- ever writes deep_premium rows, so PREMIUM is right for it. This code always
-- names the tier. Drop the default with "isPremium" next release.
ALTER TABLE "subscriptions" ADD COLUMN "tier" "MembershipTier" NOT NULL DEFAULT 'PREMIUM';

-- Staged admin edits still name the legacy column. Publish ignores that key now
-- (accessTier is the only source), so rename it in place to keep the choice:
-- true -> PREMIUM, false -> FREE. A non-boolean value (never valid input) is
-- dropped rather than guessed.
UPDATE "content_drafts"
SET "patch" = ("patch" - 'isPremium') || CASE jsonb_typeof("patch" -> 'isPremium')
    WHEN 'boolean' THEN jsonb_build_object(
      'accessTier',
      CASE WHEN ("patch" ->> 'isPremium')::boolean THEN 'PREMIUM' ELSE 'FREE' END
    )
    ELSE '{}'::jsonb
  END
WHERE "entity" IN ('SOUND_COLLECTION', 'SOUND_TRACK', 'PLANT')
  AND "patch" ? 'isPremium';
