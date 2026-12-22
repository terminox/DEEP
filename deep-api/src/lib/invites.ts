// Share & Invite: the code in a member's links, who may accept one, and the
// hearts both people receive once the new member has practised.
import { Prisma, type Invitation } from "@prisma/client";
import type { FastifyBaseLogger } from "fastify";
import { prisma } from "../prisma.js";
import { ApiError } from "./errors.js";
import { grantAward, type AwardOutcome } from "./awards.js";
import { DEFAULT_TIMEZONE, userDayKey } from "./clientDay.js";
import { resolveNow } from "./pauseSchedule.js";
import { generateCode } from "./shortCode.js";

/**
 * About 40 bits: short enough to type. A guessed code costs a signed-in account
 * its one invitation and shows a display name, nothing more.
 */
export const INVITE_CODE_LENGTH = 8;

/** How long after signing up a member can still say who invited them. */
export const ACCEPT_WINDOW_MS = 7 * 24 * 60 * 60 * 1000;

const PRACTICE_KINDS = ["SESSION_COMPLETED", "TRACK_COMPLETED", "PAUSE_ATTENDED"] as const;

const isUniqueViolation = (e: unknown) =>
  e instanceof Prisma.PrismaClientKnownRequestError && e.code === "P2002";

/** The member's code, minted on first use. */
export async function inviteCodeFor(userId: string): Promise<string> {
  for (;;) {
    const user = await prisma.user.findUnique({ where: { id: userId }, select: { inviteCode: true } });
    if (!user) throw ApiError.unauthorized();
    if (user.inviteCode) return user.inviteCode;
    try {
      // Conditional, so two first requests racing settle on one code.
      await prisma.user.updateMany({
        where: { id: userId, inviteCode: null },
        data: { inviteCode: generateCode(INVITE_CODE_LENGTH) },
      });
    } catch (e) {
      if (!isUniqueViolation(e)) throw e;
    }
  }
}

/** Whether a member who joined at `createdAt` is still new enough to accept. */
export function isWithinAcceptWindow(createdAt: Date, now: Date): boolean {
  return now.getTime() - createdAt.getTime() <= ACCEPT_WINDOW_MS;
}

/**
 * Records that `code`'s owner invited `inviteeId`. Accepting the same code again
 * returns the same invitation. A suspended owner, or a block on either side,
 * answers like an unknown code, so a refusal never gives them away.
 */
export async function acceptInvite(inviteeId: string, code: string): Promise<Invitation> {
  const [invitee, inviter, existing] = await Promise.all([
    prisma.user.findUnique({ where: { id: inviteeId }, select: { createdAt: true } }),
    prisma.user.findUnique({
      where: { inviteCode: code },
      select: { id: true, createdAt: true, suspendedAt: true },
    }),
    prisma.invitation.findUnique({ where: { inviteeId } }),
  ]);
  if (!invitee) throw ApiError.unauthorized();
  const isBlocked =
    !!inviter && (await prisma.userBlock.count({ where: betweenPair(inviter.id, inviteeId) })) > 0;
  // A block answers like a removed connection, so it can't be told apart.
  if (existing) return sameInvitationOnly(existing, isBlocked ? undefined : inviter?.id);
  // Before anything about the code's owner, so an older account learns nothing.
  if (!isWithinAcceptWindow(invitee.createdAt, new Date())) throw notEligible();
  if (!inviter || inviter.suspendedAt || isBlocked) throw unknownInvite();
  if (inviter.id === inviteeId) throw ApiError.badRequest("That's your own invite", "own_invite");
  // An inviter is always the earlier member, which also rules out two people
  // inviting each other.
  if (inviter.createdAt >= invitee.createdAt) throw notEligible();

  try {
    return await prisma.invitation.create({ data: { inviterId: inviter.id, inviteeId } });
  } catch (e) {
    if (!isUniqueViolation(e)) throw e;
    const winner = await prisma.invitation.findUniqueOrThrow({ where: { inviteeId } });
    return sameInvitationOnly(winner, inviter.id);
  }
}

const notEligible = () => ApiError.forbidden("Invites are for new members", "invite_not_eligible");
const unknownInvite = () => ApiError.notFound("No invite has this code", "invite_not_found");

function sameInvitationOnly(invitation: Invitation, inviterId: string | undefined): Invitation {
  if (invitation.inviterId === inviterId && !invitation.hiddenAt) return invitation;
  throw ApiError.conflict("You've already accepted an invite", "already_invited");
}

function betweenPair(a: string, b: string): Prisma.UserBlockWhereInput {
  return {
    OR: [
      { blockerId: a, blockedId: b },
      { blockerId: b, blockedId: a },
    ],
  };
}

/** Whether the gifts are on. A missing row reads as the column default. */
export async function inviteHeartsEnabled(): Promise<boolean> {
  const remote = await prisma.remoteConfig.findUnique({
    where: { id: 1 },
    select: { inviteHearts: true },
  });
  return remote?.inviteHearts ?? true;
}

/**
 * Pays what is owed on every open invitation `userId` is part of. Safe to call
 * after any practice and on any read: the award ledger holds each gift to one
 * row, and an invitation with nothing left to give is skipped.
 */
export async function settleInvitations(userId: string): Promise<void> {
  const open = await prisma.invitation.findMany({
    where: {
      settledAt: null,
      // Asked of the ledger, not `practisedAt`: the inviter can still collect if
      // the friend's own practice was saved but settling it failed.
      invitee: { awards: { some: { kind: { in: [...PRACTICE_KINDS] } } } },
      OR: [{ inviteeId: userId }, { inviterId: userId }],
    },
    include: {
      inviter: { select: { timezone: true } },
      invitee: { select: { timezone: true, createdAt: true } },
    },
    orderBy: { createdAt: "asc" },
  });
  if (open.length === 0) return;
  const enabled = await inviteHeartsEnabled();

  for (const invitation of open) {
    const { id, inviterId, inviteeId, invitee, inviter } = invitation;
    if (!invitation.practisedAt) {
      // The switch decides once, at the first practice. Turning it off later
      // never takes back a gift that is already owed.
      const now = new Date();
      const { count } = await prisma.invitation.updateMany({
        where: { id, practisedAt: null },
        data: { practisedAt: now, settledAt: enabled ? null : now },
      });
      // Another request got here first and is paying it.
      if (count === 0 || !enabled) continue;
    }

    const receivers = [
      { userId: inviteeId, kind: "INVITE_ACCEPTED" as const, timezone: invitee.timezone },
      // Gone if the inviter deleted their account.
      ...(inviterId ? [{ userId: inviterId, kind: "INVITE_JOINED" as const, timezone: inviter?.timezone }] : []),
    ];
    const outcomes: AwardOutcome[] = [];
    for (const { userId: receiverId, kind, timezone: known } of receivers) {
      const timezone = known ?? DEFAULT_TIMEZONE;
      outcomes.push(
        await grantAward({
          userId: receiverId,
          kind,
          // Fixed for the life of the invited account, so a retry on a later
          // day lands on the same ledger row.
          dayKey: userDayKey(invitee.createdAt, DEFAULT_TIMEZONE),
          tallyDayKey: userDayKey(resolveNow(), timezone),
          sourceId: inviteeId,
          timezone,
        }),
      );
    }
    // Only the daily cap clears with time; every other answer is final.
    if (outcomes.some((o) => o.cappedBy === "daily_cap")) continue;
    await prisma.invitation.updateMany({
      where: { id, settledAt: null },
      data: { settledAt: new Date() },
    });
  }
}

/**
 * `settleInvitations` for a practice route: the member's own award is already
 * committed, so a gift that fails must not fail their practice. The next
 * practice, or either person opening their friends, tries again.
 */
export async function settleInvitationsQuietly(userId: string, log: FastifyBaseLogger): Promise<void> {
  try {
    await settleInvitations(userId);
  } catch (e) {
    log.error({ err: e, event: "invite_settle_failed" }, "invite_settle_failed");
  }
}

export interface FriendsView {
  invitedBy: FriendRow | null;
  friends: FriendRow[];
}

export interface FriendRow {
  id: string;
  displayName: string;
  joinedAt: Date;
}

/**
 * The people `userId` is connected to through an invitation, newest first.
 * Hidden connections and blocked pairs are left out, whichever side did it.
 */
export async function friendsOf(userId: string): Promise<FriendsView> {
  const person = { select: { id: true, displayName: true, createdAt: true } };
  const [invitations, blocks] = await Promise.all([
    prisma.invitation.findMany({
      where: { hiddenAt: null, OR: [{ inviterId: userId }, { inviteeId: userId }] },
      include: { inviter: person, invitee: person },
      orderBy: { invitee: { createdAt: "desc" } },
    }),
    prisma.userBlock.findMany({
      where: { OR: [{ blockerId: userId }, { blockedId: userId }] },
      select: { blockerId: true, blockedId: true },
    }),
  ]);
  const blocked = new Set(blocks.flatMap((b) => [b.blockerId, b.blockedId]));
  blocked.delete(userId);

  const view: FriendsView = { invitedBy: null, friends: [] };
  for (const { id, inviter, invitee } of invitations) {
    const other = invitee.id === userId ? inviter : invitee;
    if (!other || blocked.has(other.id)) continue;
    const row = { id, displayName: other.displayName, joinedAt: other.createdAt };
    if (other === inviter) view.invitedBy = row;
    else view.friends.push(row);
  }
  return view;
}
