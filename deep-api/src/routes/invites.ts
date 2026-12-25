import type { FastifyInstance } from "fastify";
import { z } from "zod";
import { prisma } from "../prisma.js";
import { requireAuth } from "../auth/middleware.js";
import { AWARD_CONFIG } from "../lib/awardRules.js";
import { requestTimezone, rememberTimezone } from "../lib/clientDay.js";
import { ApiError } from "../lib/errors.js";
import {
  INVITE_CODE_LENGTH,
  acceptInvite,
  friendsOf,
  inviteCodeFor,
  inviteHeartsEnabled,
  isWithinAcceptWindow,
  settleInvitations,
  type FriendRow,
} from "../lib/invites.js";
import { Cooldown } from "../lib/rateLimit.js";
import { normalizeCode } from "../lib/shortCode.js";

// Share & Invite. A member's code, who joined through it, and accepting one.
// There is no public lookup: a link never says whose it is.

export const acceptCooldown = new Cooldown(1_000);

const acceptBody = z.object({ code: z.string().max(64) });
const idParam = z.object({ id: z.string().min(1) });

function serializeFriend(friend: FriendRow) {
  return {
    id: friend.id,
    displayName: friend.displayName,
    joinedAt: friend.joinedAt.toISOString(),
  };
}

async function friendsPayload(userId: string) {
  const [code, user, everInvited, view, received, enabled] = await Promise.all([
    inviteCodeFor(userId),
    prisma.user.findUnique({ where: { id: userId }, select: { createdAt: true } }),
    prisma.invitation.count({ where: { inviteeId: userId } }),
    friendsOf(userId),
    prisma.award.aggregate({
      where: { userId, kind: { in: ["INVITE_JOINED", "INVITE_ACCEPTED"] } },
      _sum: { hearts: true },
    }),
    inviteHeartsEnabled(),
  ]);
  if (!user) throw ApiError.unauthorized();
  return {
    code,
    giftHearts: enabled ? AWARD_CONFIG.INVITE_JOINED.hearts : 0,
    heartsReceived: received._sum.hearts ?? 0,
    canAcceptInvite: everInvited === 0 && isWithinAcceptWindow(user.createdAt, new Date()),
    invitedBy: view.invitedBy ? serializeFriend(view.invitedBy) : null,
    friends: view.friends.map(serializeFriend),
  };
}

export async function inviteRoutes(app: FastifyInstance) {
  // Settles first, so a gift that was waiting out a daily cap is paid by the
  // time the member looks.
  app.get("/me/friends", { preHandler: requireAuth }, async (req) => {
    const userId = req.auth!.sub;
    await settleInvitations(userId);
    return friendsPayload(userId);
  });

  app.post("/me/invite/accept", { preHandler: requireAuth }, async (req) => {
    const userId = req.auth!.sub;
    const code = normalizeCode(acceptBody.parse(req.body).code, INVITE_CODE_LENGTH);
    acceptCooldown.hit(userId);
    if (!code) throw ApiError.notFound("No invite has this code", "invite_not_found");
    await acceptInvite(userId, code);

    const user = await prisma.user.findUnique({ where: { id: userId }, select: { timezone: true } });
    rememberTimezone(userId, requestTimezone(req, user?.timezone), user?.timezone);
    await settleInvitations(userId);
    return friendsPayload(userId);
  });

  // Hides the connection from both people. Scoped to the caller, so an id that
  // is unknown or someone else's is a quiet no-op.
  app.delete("/me/friends/:id", { preHandler: requireAuth }, async (req) => {
    const { id } = idParam.parse(req.params);
    const userId = req.auth!.sub;
    await prisma.invitation.updateMany({
      where: { id, hiddenAt: null, OR: [{ inviterId: userId }, { inviteeId: userId }] },
      data: { hiddenAt: new Date() },
    });
    return { ok: true };
  });
}
