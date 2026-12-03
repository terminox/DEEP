-- CreateTable
CREATE TABLE "passport_issues" (
    "code" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "contentHash" TEXT NOT NULL,
    "snapshot" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "passport_issues_pkey" PRIMARY KEY ("code")
);

-- CreateIndex
CREATE INDEX "passport_issues_userId_createdAt_idx" ON "passport_issues"("userId", "createdAt");

-- AddForeignKey
ALTER TABLE "passport_issues" ADD CONSTRAINT "passport_issues_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
