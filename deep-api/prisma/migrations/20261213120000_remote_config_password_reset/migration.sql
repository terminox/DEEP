-- AlterTable
-- Additive with a default: the previous API revision serving during deploy
-- never names the column, so its reads and writes keep working.
ALTER TABLE "remote_config" ADD COLUMN     "passwordReset" BOOLEAN NOT NULL DEFAULT false;
