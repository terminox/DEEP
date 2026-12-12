import type { FastifyInstance, FastifyRequest } from "fastify";
import { z } from "zod";
import { prisma } from "../prisma.js";
import { ApiError } from "../lib/errors.js";
import { hashPassword, verifyPassword } from "../auth/password.js";
import { createSession, rotateSession, revokeSession } from "../auth/sessions.js";
import { requireAuth } from "../auth/middleware.js";
import { serializeUser } from "../lib/serialize.js";
import { requestEntitlement } from "../lib/entitlement.js";
import { isRejectedText } from "../lib/contentFilter.js";
import { Cooldown } from "../lib/rateLimit.js";
import { mailer, type MailSending } from "../lib/mailer.js";
import { passwordResetEmail } from "../lib/resetEmail.js";
import { currentLanguage } from "../lib/requestLanguage.js";
import {
  RESET_CODE_MAX_ATTEMPTS,
  RESET_CODE_TTL_MS,
  generateResetCode,
  hashResetCode,
  resetCodeMatches,
} from "../auth/passwordReset.js";

const signupSchema = z.object({
  email: z.string().email(),
  password: z.string().min(8),
  // The name rides on every peace message the member shares, so it is capped
  // and runs through the same word filter as the message text.
  displayName: z.string().trim().min(1).max(40),
});

const loginSchema = z.object({
  email: z.string().email(),
  password: z.string().min(1),
});

const refreshSchema = z.object({ refreshToken: z.string().min(1) });

const forgotSchema = z.object({ email: z.string().email() });

const resetSchema = z.object({
  email: z.string().email(),
  code: z.string().trim().regex(/^\d{6}$/),
  password: z.string().min(8),
});

// One code email per address a minute, so the inbox can't be flooded and a
// code can't be re-rolled faster than its five guesses are spent. The per-IP
// window is looser: it only slows a sweep across many addresses.
export const forgotEmailCooldown = new Cooldown(60_000);
export const forgotIpCooldown = new Cooldown(5_000);

// Every reason a reset can't go ahead answers the same, so the response never
// says whether the address has an account.
const invalidResetCode = () =>
  ApiError.badRequest("That code is incorrect or has expired", "invalid_reset_code");

function requireMailer(): MailSending {
  if (!mailer) throw new ApiError(503, "not_configured", "Email is not configured");
  return mailer;
}

function device(req: FastifyRequest) {
  return { userAgent: req.headers["user-agent"], ip: req.ip };
}

export async function authRoutes(app: FastifyInstance) {
  app.post("/auth/signup", async (req) => {
    const body = signupSchema.parse(req.body);
    if (isRejectedText(body.displayName)) {
      throw ApiError.unprocessable("Please choose a different name", "display_name_rejected");
    }
    const email = body.email.toLowerCase();

    const existing = await prisma.user.findUnique({ where: { email } });
    if (existing) throw ApiError.conflict("Email already registered", "email_taken");

    const user = await prisma.user.create({
      data: {
        email,
        passwordHash: await hashPassword(body.password),
        displayName: body.displayName,
      },
    });

    const tokens = await createSession(user.id, user.role, device(req));
    return {
      user: serializeUser(user),
      entitlement: await requestEntitlement(req, user.id),
      ...tokens,
    };
  });

  app.post("/auth/login", async (req) => {
    const body = loginSchema.parse(req.body);
    const user = await prisma.user.findUnique({
      where: { email: body.email.toLowerCase() },
    });
    if (!user || !(await verifyPassword(user.passwordHash, body.password))) {
      throw ApiError.unauthorized("Incorrect email or password", "invalid_credentials");
    }
    const tokens = await createSession(user.id, user.role, device(req));
    return {
      user: serializeUser(user),
      entitlement: await requestEntitlement(req, user.id),
      ...tokens,
    };
  });

  app.post("/auth/refresh", async (req) => {
    const body = refreshSchema.parse(req.body);
    return rotateSession(body.refreshToken, device(req));
  });

  // Always answers ok for a well-formed address, account or not.
  app.post("/auth/password/forgot", async (req) => {
    const body = forgotSchema.parse(req.body);
    const sender = requireMailer();
    const email = body.email.toLowerCase();
    forgotIpCooldown.hit(req.ip);
    forgotEmailCooldown.hit(email);

    const user = await prisma.user.findUnique({ where: { email } });
    if (!user) return { ok: true };

    const code = generateResetCode();
    await prisma.$transaction([
      prisma.passwordResetCode.deleteMany({ where: { userId: user.id, consumedAt: null } }),
      prisma.passwordResetCode.create({
        data: {
          userId: user.id,
          codeHash: hashResetCode(user.id, code),
          expiresAt: new Date(Date.now() + RESET_CODE_TTL_MS),
        },
      }),
    ]);
    try {
      await sender.send(passwordResetEmail(user.email, user.displayName, code, currentLanguage()));
    } catch (e) {
      req.log.error({ err: e }, "password reset email failed");
      throw new ApiError(502, "mail_failed", "We couldn't send the email");
    }
    return { ok: true };
  });

  // Sets the new password, ends every session the account had, and signs in.
  app.post("/auth/password/reset", async (req) => {
    const body = resetSchema.parse(req.body);
    const user = await prisma.user.findUnique({ where: { email: body.email.toLowerCase() } });
    if (!user) throw invalidResetCode();

    const pending = await prisma.passwordResetCode.findFirst({
      where: { userId: user.id, consumedAt: null },
      orderBy: { createdAt: "desc" },
    });
    if (
      !pending ||
      pending.expiresAt.getTime() < Date.now() ||
      pending.attempts >= RESET_CODE_MAX_ATTEMPTS
    ) {
      throw invalidResetCode();
    }
    if (!resetCodeMatches(user.id, body.code, pending.codeHash)) {
      await prisma.passwordResetCode.update({
        where: { id: pending.id },
        data: { attempts: { increment: 1 } },
      });
      throw invalidResetCode();
    }

    const now = new Date();
    const passwordHash = await hashPassword(body.password);
    // The consume is conditional, so two requests racing with the same code
    // can't both reset.
    const consumed = await prisma.$transaction(async (tx) => {
      const { count } = await tx.passwordResetCode.updateMany({
        where: { id: pending.id, consumedAt: null },
        data: { consumedAt: now },
      });
      if (count === 0) return false;
      await tx.user.update({ where: { id: user.id }, data: { passwordHash } });
      await tx.authSession.updateMany({
        where: { userId: user.id, revokedAt: null },
        data: { revokedAt: now },
      });
      return true;
    });
    if (!consumed) throw invalidResetCode();

    const tokens = await createSession(user.id, user.role, device(req));
    return {
      user: serializeUser(user),
      entitlement: await requestEntitlement(req, user.id),
      ...tokens,
    };
  });

  app.post("/auth/logout", { preHandler: requireAuth }, async (req) => {
    await revokeSession(req.auth!.sid);
    return { ok: true };
  });

  app.get("/me", { preHandler: requireAuth }, async (req) => {
    const user = await prisma.user.findUnique({ where: { id: req.auth!.sub } });
    if (!user) throw ApiError.notFound("User not found");
    // DEEP Premium rides beside `user`, never inside it: serializeUser is also
    // the admin user list's shape, which must not pay to load subscriptions.
    return { user: serializeUser(user), entitlement: await requestEntitlement(req, user.id) };
  });

  app.delete("/me", { preHandler: requireAuth }, async (req) => {
    // AuthSession + OnboardingProfile cascade (see schema.prisma). Idempotent
    // like logout: a repeat delete of an already-gone user still returns ok.
    await prisma.user.delete({ where: { id: req.auth!.sub } }).catch((e) => {
      if (e?.code !== "P2025") throw e;
    });
    return { ok: true };
  });
}
