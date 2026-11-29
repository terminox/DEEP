-- AlterEnum
-- Safe inside this migration's transaction on PG 12+ precisely because nothing
-- below inserts a draft using the new value.
ALTER TYPE "DraftEntity" ADD VALUE 'REMOTE_CONFIG';

-- CreateTable
-- Not seeded: a missing row reads as the column defaults, which are the
-- shipped behaviour (no paywall in onboarding).
CREATE TABLE "remote_config" (
    "id" INTEGER NOT NULL DEFAULT 1,
    "onboardingPaywall" BOOLEAN NOT NULL DEFAULT false,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "remote_config_pkey" PRIMARY KEY ("id")
);
