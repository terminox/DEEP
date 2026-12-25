-- AlterEnum
-- Safe inside this migration's transaction on PG 12+ because nothing below
-- inserts an award using the new values.
ALTER TYPE "AwardKind" ADD VALUE 'INVITE_JOINED';
ALTER TYPE "AwardKind" ADD VALUE 'INVITE_ACCEPTED';

-- AlterTable
-- Both columns are additive: the previous API revision serving during deploy
-- never names them.
ALTER TABLE "users" ADD COLUMN     "inviteCode" TEXT;
ALTER TABLE "remote_config" ADD COLUMN     "inviteHearts" BOOLEAN NOT NULL DEFAULT true;

-- CreateTable
CREATE TABLE "invitations" (
    "id" TEXT NOT NULL,
    "inviterId" TEXT,
    "inviteeId" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "practisedAt" TIMESTAMP(3),
    "settledAt" TIMESTAMP(3),
    "hiddenAt" TIMESTAMP(3),

    CONSTRAINT "invitations_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "users_inviteCode_key" ON "users"("inviteCode");
CREATE UNIQUE INDEX "invitations_inviteeId_key" ON "invitations"("inviteeId");
CREATE INDEX "invitations_inviterId_idx" ON "invitations"("inviterId");

-- AddForeignKey
ALTER TABLE "invitations" ADD CONSTRAINT "invitations_inviterId_fkey" FOREIGN KEY ("inviterId") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "invitations" ADD CONSTRAINT "invitations_inviteeId_fkey" FOREIGN KEY ("inviteeId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
