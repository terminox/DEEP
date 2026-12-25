import type { FastifyInstance, FastifyRequest } from "fastify";
import { z, ZodError } from "zod";
import { prisma } from "../prisma.js";
import { env } from "../env.js";
import { ApiError } from "../lib/errors.js";
import { isRejectedText } from "../lib/contentFilter.js";
import { requireAuth } from "../auth/middleware.js";
import { requestMemberTier } from "../lib/entitlement.js";
import { markVariesByCaller } from "../lib/premiumContent.js";
import { requestTimezone } from "../lib/clientDay.js";
import { mediaUrl } from "../lib/media.js";
import { loadPassport } from "../lib/passport/load.js";
import { cleanHolderName, passportSnapshotSchema, servePassport, type PassportSnapshot } from "../lib/passport/record.js";
import { CODE_LENGTH, contentHash } from "../lib/passport/code.js";
import { displayCode, generateCode, normalizeCode } from "../lib/shortCode.js";

// The Growth Passport (DEEP Premium): the member's live record, the frozen
// issues they export, and the public page a reviewer verifies a code on.

const ISSUES_PER_DAY = 20;
const DAY_MS = 24 * 60 * 60 * 1000;

function issueRef(code: string, issuedAt: Date) {
  const display = displayCode(code);
  return {
    code,
    displayCode: display,
    verifyUrl: `${env.PASSPORT_VERIFY_BASE_URL.replace(/\/$/, "")}/${display}`,
    issuedAt: issuedAt.toISOString(),
  };
}

function serveIssue(row: { code: string; createdAt: Date; snapshot: unknown }) {
  const snapshot = passportSnapshotSchema.parse(row.snapshot);
  return { ...issueRef(row.code, row.createdAt), passport: servePassport(snapshot, mediaUrl) };
}

async function requirePremium(req: FastifyRequest) {
  // DEEP Premium only: a DEEP Supporter membership does not include it.
  if ((await requestMemberTier(req)) !== "PREMIUM") {
    throw ApiError.forbidden("The Growth Passport is DEEP Premium", "premium_locked");
  }
}

async function memberPassport(req: FastifyRequest, holderName?: string): Promise<PassportSnapshot> {
  const snapshot = await loadPassport(req.auth!.sub, {
    requestTimezone: requestTimezone(req),
    holderName,
  });
  if (!snapshot) throw ApiError.unauthorized();
  return snapshot;
}

const issueBody = z.object({ holderName: z.string().max(200).optional() });

export async function passportRoutes(app: FastifyInstance) {
  app.get("/me/passport", { preHandler: requireAuth }, async (req, reply) => {
    await requirePremium(req);
    const [snapshot, latest] = await Promise.all([
      memberPassport(req),
      prisma.passportIssue.findFirst({
        where: { userId: req.auth!.sub },
        orderBy: { createdAt: "desc" },
        select: { code: true, createdAt: true },
      }),
    ]);
    markVariesByCaller(reply);
    return {
      passport: servePassport(snapshot, mediaUrl),
      latestIssue: latest ? issueRef(latest.code, latest.createdAt) : null,
    };
  });

  app.post("/me/passport/issues", { preHandler: requireAuth }, async (req, reply) => {
    await requirePremium(req);
    const body = issueBody.parse(req.body ?? {});
    let holderName: string | undefined;
    if (body.holderName !== undefined) {
      const cleaned = cleanHolderName(body.holderName);
      if (cleaned === null) {
        throw new ZodError([
          { code: "custom", path: ["holderName"], message: "Name must be 1 to 60 printable characters" },
        ]);
      }
      if (isRejectedText(cleaned)) {
        throw ApiError.unprocessable("Please choose a different name", "display_name_rejected");
      }
      holderName = cleaned;
    }
    const userId = req.auth!.sub;
    const snapshot = passportSnapshotSchema.parse(await memberPassport(req, holderName));
    const hash = contentHash(snapshot);

    // Serialized per member, so a double-tapped export cannot mint two codes
    // for the same content or slip past the daily cap.
    const { row, created } = await prisma.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${`passport:${userId}`}))`;
      const latest = await tx.passportIssue.findFirst({
        where: { userId },
        orderBy: { createdAt: "desc" },
      });
      if (latest?.contentHash === hash) return { row: latest, created: false };

      const recent = await tx.passportIssue.count({
        where: { userId, createdAt: { gt: new Date(Date.now() - DAY_MS) } },
      });
      if (recent >= ISSUES_PER_DAY) {
        throw new ApiError(429, "rate_limited", "Too many passports issued today");
      }
      const row = await tx.passportIssue.create({
        data: { code: generateCode(CODE_LENGTH), userId, contentHash: hash, snapshot },
      });
      return { row, created: true };
    });

    markVariesByCaller(reply);
    reply.status(created ? 201 : 200);
    return { issue: serveIssue(row) };
  });

  app.get<{ Params: { code: string } }>("/passport/verify/:code", async (req, reply) => {
    reply.header("Cache-Control", "no-store");
    reply.header("X-Robots-Tag", "noindex");
    const code = normalizeCode(req.params.code, CODE_LENGTH);
    const row = code
      ? await prisma.passportIssue.findUnique({
          where: { code },
          select: { code: true, createdAt: true, snapshot: true },
        })
      : null;
    if (!row) throw ApiError.notFound("No passport has this code", "passport_not_found");
    return { issue: serveIssue(row) };
  });
}
