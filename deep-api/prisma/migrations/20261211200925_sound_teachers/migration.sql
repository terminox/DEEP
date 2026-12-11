-- DEEP Teacher: a track can name its teacher, so a collection can offer one
-- teacher's sessions on their own. Additive only: the previous API revision
-- serving during deploy never names "teacherId", and the column is nullable,
-- so its writes keep working.

-- AlterEnum
ALTER TYPE "DraftEntity" ADD VALUE 'SOUND_TEACHER';

-- AlterTable
ALTER TABLE "sound_tracks" ADD COLUMN     "teacherId" TEXT;

-- CreateTable
CREATE TABLE "sound_teachers" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "bio" TEXT,
    "imageUrl" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "sound_teachers_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "sound_tracks_teacherId_idx" ON "sound_tracks"("teacherId");

-- AddForeignKey
ALTER TABLE "sound_tracks" ADD CONSTRAINT "sound_tracks_teacherId_fkey" FOREIGN KEY ("teacherId") REFERENCES "sound_teachers"("id") ON DELETE SET NULL ON UPDATE CASCADE;
