// Dev-only: flip a user's membership (DEEP Premium by default, or DEEP
// Supporter) without a purchase, so every tier-gated screen can be QA'd on a
// simulator. Registered only when ALLOW_DEV_ENTITLEMENT is on — the route does
// not exist anywhere real (same guard shape as the Global Pause time-travel
// routes).
//
//   POST /dev/premium { "email": "qa@deep.test", "active": true }
//   POST /dev/premium { "email": "qa@deep.test", "active": true, "tier": "SUPPORTER" }
//   POST /dev/premium { "userId": "<uuid>", "active": true, "expiresInSeconds": 120 }
//   POST /dev/premium { "email": "qa@deep.test", "active": false }
import type { FastifyInstance } from "fastify";
import { MembershipTier } from "@prisma/client";
import { z } from "zod";
import { env } from "../env.js";
import { prisma } from "../prisma.js";
import { ApiError } from "../lib/errors.js";
import { serializeEntitlement } from "../lib/entitlement.js";
import type { SubscriptionState } from "../lib/revenuecat/derive.js";

const bodySchema = z
  .object({
    userId: z.string().uuid().optional(),
    email: z.string().email().optional(),
    active: z.boolean(),
    tier: z.nativeEnum(MembershipTier).default("PREMIUM"),
    // Defaults to the tier's own product (see DEFAULT_PRODUCT).
    productId: z.string().min(1).optional(),
    // Omit for a non-expiring grant; set it to watch an expiry happen.
    expiresInSeconds: z.number().int().positive().optional(),
    periodType: z.enum(["NORMAL", "TRIAL", "INTRO"]).default("NORMAL"),
  })
  .refine((b) => b.userId || b.email, { message: "userId or email required" });

const DEFAULT_PRODUCT: Record<MembershipTier, string> = {
  PREMIUM: "deep.pro.yearly",
  SUPPORTER: "deep.supporter.monthly",
};

export async function devPremiumRoutes(app: FastifyInstance) {
  if (!env.ALLOW_DEV_ENTITLEMENT) return;

  app.post("/dev/premium", async (req) => {
    const body = bodySchema.parse(req.body);
    const user = await prisma.user.findUnique({
      where: body.userId ? { id: body.userId } : { email: body.email!.toLowerCase() },
    });
    if (!user) throw ApiError.notFound("User not found");

    // Real clock on purpose (see lib/entitlement.ts). lastEventAt = now makes
    // this grant newer than any webhook already applied.
    const now = new Date();
    let row;
    if (body.active) {
      const expiresAt = body.expiresInSeconds
        ? new Date(now.getTime() + body.expiresInSeconds * 1000)
        : null;
      const data = {
        entitlementId:
          body.tier === "PREMIUM"
            ? env.REVENUECAT_ENTITLEMENT_ID
            : env.REVENUECAT_SUPPORTER_ENTITLEMENT_ID,
        tier: body.tier,
        productId: body.productId ?? DEFAULT_PRODUCT[body.tier],
        store: "PROMOTIONAL",
        environment: "SANDBOX",
        periodType: body.periodType,
        expiresAt,
        gracePeriodExpiresAt: null,
        willRenew: false,
        billingIssueDetectedAt: null,
        unsubscribedAt: null,
        revokedAt: null,
        lastEventAt: now,
        // Typed so the tier stays required here even though the column has a
        // one-release default (see the access_tiers migration).
      } satisfies SubscriptionState & { lastEventAt: Date };
      row = await prisma.subscription.upsert({
        where: { userId: user.id },
        create: { userId: user.id, ...data },
        update: data,
      });
    } else {
      await prisma.subscription.updateMany({
        where: { userId: user.id },
        data: { revokedAt: now, willRenew: false, lastEventAt: now },
      });
      row = await prisma.subscription.findUnique({ where: { userId: user.id } });
    }
    return { userId: user.id, entitlement: serializeEntitlement(row) };
  });
}
