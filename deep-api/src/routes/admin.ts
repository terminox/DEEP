// Admin content routes.
//
// Content writes here do NOT touch the live tables: they stage a change that an
// admin must explicitly publish (see lib/drafts). Reads merge the live row with
// whatever is staged for it, so the panel shows work in progress while the app
// keeps serving the last published state. Two things stay immediate on purpose -
// peace-message moderation, which cannot wait for a publish, and media uploads,
// which write bytes only.
import type { FastifyInstance, FastifyRequest } from "fastify";
import { z } from "zod";
import type {
  SoundCategory,
  SoundCollection,
  SoundTrack,
  SoundTeacher,
  TrackLyrics,
  PauseConfig,
  PauseSlot,
  PauseWelcomeMessage,
  PauseIntentionOption,
  RemoteConfig,
  User,
} from "@prisma/client";
import { PeaceMessageReportReason } from "@prisma/client";
import { prisma } from "../prisma.js";
import { ApiError } from "../lib/errors.js";
import { verifyPassword } from "../auth/password.js";
import { createSession } from "../auth/sessions.js";
import { requireRole } from "../auth/middleware.js";
import { ADMIN_ACCESS } from "../lib/premiumContent.js";
import { serializeEntitlement } from "../lib/entitlement.js";
import { MEDIA_RULES, requireUploadedFile, saveUploadedMedia } from "../lib/upload.js";
import { readAudioDurationSeconds } from "../lib/audioDuration.js";
import { mailer } from "../lib/mailer.js";
import {
  serializeUser,
  serializeCategory,
  serializeCollection,
  serializeTrack,
  serializeTeacher,
  serializeLyrics,
} from "../lib/serialize.js";
import {
  categoryBody,
  collectionBody,
  trackBody,
  teacherBody,
  pauseConfigBody,
  pauseSlotBody,
  welcomeMessageBody,
  intentionBody,
  remoteConfigBody,
} from "../lib/drafts/registry.js";
import { resolveMany, resolveOne, withPending } from "../lib/drafts/overlay.js";
import {
  stageCreate,
  stageDelete,
  stageDeleteBy,
  stageReorder,
  stageSingleton,
  stageUpdate,
  stageUpsertBy,
} from "../lib/drafts/stage.js";
import {
  discard,
  pendingChanges,
  pendingCount,
  publish,
  validate,
} from "../lib/drafts/publish.js";
import { scheduleProblems, type PhaseTimes } from "../lib/drafts/validators.js";

const adminOnly = { preHandler: requireRole("ADMIN") };

// Every sound serializer below passes ADMIN_ACCESS: the panel must see (and
// preview) every audio URL whatever the admin's own DEEP Premium standing.

/** Who staged the change. requireRole has already put the claims on the request. */
function actor(req: FastifyRequest): string {
  return req.auth!.sub;
}

/**
 * The Global Pause schedule as the admin screen currently shows it: live rows
 * overlaid with everything staged, with `override` applied on top for the edit
 * about to be made. Refuses the write if the resulting schedule doesn't hold
 * together.
 *
 * One helper for all four write paths — the config PUT and the three session
 * routes — because none of the rules can be judged from a single record: the
 * meditation's length lives on the config while the windows live on the
 * sessions, so a longer track can overrun some sessions and not others. The
 * publish path runs the same rules over a different set (see
 * validatePauseSchedule in lib/drafts/publish.ts).
 */
async function assertScheduleValid(override: {
  /** Replaces the staged length, for a config write that changes the track. */
  meditationDurationSeconds?: number;
  /** Replaces (or, with a fresh id, adds) one session. */
  slot?: PhaseTimes & { id: string };
  /** Removes one session. */
  removeSlotId?: string;
}): Promise<void> {
  const resolvedConfig = await resolveOne<PauseConfig>("PAUSE_CONFIG", "1");
  const duration =
    override.meditationDurationSeconds ??
    resolvedConfig?.row.meditationDurationSeconds ??
    0;

  const resolvedSlots = await resolveMany<PauseSlot>(
    "PAUSE_SLOT",
    await prisma.pauseSlot.findMany(),
    { sort: false },
  );
  const byId = new Map<string, PhaseTimes & { id: string }>(
    resolvedSlots
      // resolveMany keeps a row staged for deletion, marked rather than
      // removed, so the admin screen can still show what will go. The schedule
      // it *will* be is the one without them — dropping them here is what makes
      // "you cannot remove the last session" true when the others are already
      // staged for deletion.
      .filter((r) => r.pending?.op !== "DELETE")
      .map((r) => [r.row.id, r.row as PhaseTimes & { id: string }]),
  );
  if (override.removeSlotId) byId.delete(override.removeSlotId);
  if (override.slot) byId.set(override.slot.id, override.slot);

  const { blockers } = scheduleProblems([...byId.values()], duration);
  if (blockers.length > 0) {
    throw ApiError.badRequest(blockers.join(" "), "invalid_pause_schedule");
  }
}

const idParam = z.object({ id: z.string() });
const reorderBody = z.object({ ids: z.array(z.string()) });

/**
 * Every sound row, resolved through its drafts. Counting collections per
 * category and tracks per collection has to happen over the resolved lists, not
 * over Prisma's _count, or a staged create would go uncounted and a staged
 * delete would still be counted.
 */
async function resolvedSoundTree() {
  const [categories, collections, tracks, lyrics] = await Promise.all([
    prisma.soundCategory.findMany(),
    prisma.soundCollection.findMany(),
    prisma.soundTrack.findMany(),
    prisma.trackLyrics.findMany({ select: { id: true, trackId: true, languageCode: true } }),
  ]);
  return {
    categories: await resolveMany<SoundCategory>("SOUND_CATEGORY", categories),
    collections: await resolveMany<SoundCollection>("SOUND_COLLECTION", collections),
    tracks: await resolveMany<SoundTrack>("SOUND_TRACK", tracks),
    lyrics: await resolveMany("TRACK_LYRICS", lyrics, { sort: false }),
  };
}

export async function adminRoutes(app: FastifyInstance) {
  // ---- Admin auth ----
  app.post("/admin/auth/login", async (req) => {
    const body = z
      .object({ email: z.string().email(), password: z.string().min(1) })
      .parse(req.body);
    const user = await prisma.user.findUnique({
      where: { email: body.email.toLowerCase() },
    });
    if (
      !user ||
      user.role !== "ADMIN" ||
      !(await verifyPassword(user.passwordHash, body.password))
    ) {
      throw ApiError.unauthorized("Invalid admin credentials", "invalid_credentials");
    }
    const tokens = await createSession(user.id, user.role, {
      userAgent: req.headers["user-agent"],
      ip: req.ip,
    });
    return { user: serializeUser(user), ...tokens };
  });

  // ---- Users (oversight, plus peace-message suspension) ----
  // `suspendedAt` rides on the admin view only: serializeUser is also what a
  // member gets back about themselves.
  const serializeAdminUser = (user: User) => ({
    ...serializeUser(user),
    suspendedAt: user.suspendedAt?.toISOString() ?? null,
  });

  app.get("/admin/users", adminOnly, async () => {
    const users = await prisma.user.findMany({ orderBy: { createdAt: "desc" } });
    return { users: users.map(serializeAdminUser) };
  });

  // Suspension (the Terms' "suspend accounts"): the member can't post peace
  // messages, and the ones they shared leave every public feed. Their session,
  // garden and everything else keep working; unsuspending brings it all back.
  app.patch("/admin/users/:id", adminOnly, async (req) => {
    const { id } = z.object({ id: z.string().uuid() }).parse(req.params);
    const body = z.object({ suspended: z.boolean() }).parse(req.body);
    const existing = await prisma.user.findUnique({ where: { id } });
    if (!existing) throw ApiError.notFound("User not found", "user_not_found");
    // Suspending again keeps the original date.
    const suspendedAt = body.suspended ? (existing.suspendedAt ?? new Date()) : null;
    const user = await prisma.user.update({ where: { id }, data: { suspendedAt } });
    return { user: serializeAdminUser(user) };
  });

  // How many members invites have brought in. An invited member who deletes
  // their account leaves these totals.
  app.get("/admin/invites/stats", adminOnly, async () => {
    const [joined, practised] = await Promise.all([
      prisma.invitation.count(),
      prisma.invitation.count({ where: { practisedAt: { not: null } } }),
    ]);
    return { stats: { joined, practised } };
  });

  // Connections either person has removed still count here: this is support's
  // record of what happened, not what the members see.
  app.get("/admin/users/:id/invites", adminOnly, async (req) => {
    const { id } = z.object({ id: z.string().uuid() }).parse(req.params);
    const user = await prisma.user.findUnique({
      where: { id },
      select: {
        invitedThrough: {
          select: { inviter: { select: { id: true, displayName: true } } },
        },
        invitationsMade: { select: { practisedAt: true } },
      },
    });
    if (!user) throw ApiError.notFound("User not found", "user_not_found");
    return {
      invites: {
        invitedBy: user.invitedThrough?.inviter ?? null,
        joined: user.invitationsMade.length,
        practised: user.invitationsMade.filter((i) => i.practisedAt !== null).length,
      },
    };
  });

  // One user's membership (DEEP Supporter / DEEP Premium), for support: the Subscription row as
  // RevenueCat last reported it, plus the most recent webhook deliveries. Kept
  // off the list above on purpose — /admin/users never loads subscriptions.
  //
  // Events match on the resolved userId OR the raw app user id, so a delivery
  // that arrived before the account resolved (UNKNOWN_USER) still shows here.
  app.get("/admin/users/:id/membership", adminOnly, async (req) => {
    const { id } = z.object({ id: z.string().uuid() }).parse(req.params);
    const user = await prisma.user.findUnique({ where: { id }, select: { id: true } });
    if (!user) throw ApiError.notFound("User not found", "user_not_found");

    const now = new Date();
    const [sub, events] = await Promise.all([
      prisma.subscription.findUnique({ where: { userId: id } }),
      prisma.revenueCatEvent.findMany({
        where: { OR: [{ userId: id }, { appUserId: id }] },
        orderBy: { receivedAt: "desc" },
        take: 20,
        select: {
          id: true,
          type: true,
          environment: true,
          outcome: true,
          eventAt: true,
          receivedAt: true,
        },
      }),
    ]);
    const entitlement = serializeEntitlement(sub, now);
    return {
      membership: {
        active: entitlement.active,
        tier: entitlement.tier,
        inGracePeriod: entitlement.inGracePeriod,
        subscription: sub
          ? {
              entitlementId: sub.entitlementId,
              tier: sub.tier,
              productId: sub.productId,
              store: sub.store,
              environment: sub.environment,
              periodType: sub.periodType,
              expiresAt: sub.expiresAt?.toISOString() ?? null,
              gracePeriodExpiresAt: sub.gracePeriodExpiresAt?.toISOString() ?? null,
              willRenew: sub.willRenew,
              billingIssueDetectedAt: sub.billingIssueDetectedAt?.toISOString() ?? null,
              unsubscribedAt: sub.unsubscribedAt?.toISOString() ?? null,
              revokedAt: sub.revokedAt?.toISOString() ?? null,
              lastEventAt: sub.lastEventAt.toISOString(),
              updatedAt: sub.updatedAt.toISOString(),
            }
          : null,
        events: events.map((e) => ({
          id: e.id,
          type: e.type,
          environment: e.environment,
          outcome: e.outcome,
          eventAt: e.eventAt.toISOString(),
          receivedAt: e.receivedAt.toISOString(),
        })),
      },
    };
  });

  // ---- Pending changes: review, publish, discard ----

  app.get("/admin/changes", adminOnly, async () => {
    const changes = await pendingChanges();
    return { changes, count: changes.length };
  });

  // Cheap enough to poll from the nav badge on every page.
  app.get("/admin/changes/count", adminOnly, async () => {
    return { count: await pendingCount() };
  });

  const selectionBody = z
    .object({ refs: z.array(z.string()).optional(), all: z.boolean().optional() })
    .refine((b) => b.all === true || (b.refs?.length ?? 0) > 0, {
      message: "select at least one change, or pass all: true",
    });

  /** Dry run: what publishing this selection would do, and what would stop it. */
  app.post("/admin/changes/validate", adminOnly, async (req) => {
    const body = selectionBody.parse(req.body);
    return validate(body.all ? "all" : body.refs!);
  });

  app.post("/admin/changes/publish", adminOnly, async (req) => {
    const body = selectionBody.parse(req.body);
    return publish(body.all ? "all" : body.refs!);
  });

  app.post("/admin/changes/discard", adminOnly, async (req) => {
    const body = selectionBody.parse(req.body);
    return discard(body.all ? "all" : body.refs!);
  });

  // ---- Categories ----
  app.get("/admin/categories", adminOnly, async () => {
    const tree = await resolvedSoundTree();
    return {
      categories: tree.categories.map((c) =>
        withPending(
          serializeCategory(
            {
              ...c.row,
              _count: {
                collections: tree.collections.filter((col) => col.row.categoryId === c.row.id).length,
              },
            },
            ADMIN_ACCESS,
          ),
          c.pending,
        ),
      ),
    };
  });

  app.post("/admin/categories", adminOnly, async (req) => {
    const body = categoryBody.parse(req.body);
    const staged = await stageCreate<SoundCategory>("SOUND_CATEGORY", body, actor(req));
    return { category: withPending(serializeCategory(staged.row, ADMIN_ACCESS), staged.pending) };
  });

  app.patch("/admin/categories/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = categoryBody.partial().parse(req.body);
    const staged = await stageUpdate<SoundCategory>("SOUND_CATEGORY", id, body, actor(req));
    return { category: withPending(serializeCategory(staged.row, ADMIN_ACCESS), staged.pending) };
  });

  app.delete("/admin/categories/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    await stageDelete("SOUND_CATEGORY", id, actor(req));
    return { ok: true };
  });

  app.post("/admin/categories/reorder", adminOnly, async (req) => {
    const { ids } = reorderBody.parse(req.body);
    await stageReorder("SOUND_CATEGORY", ids, actor(req));
    return { ok: true };
  });

  // ---- Collections ----
  app.get("/admin/collections", adminOnly, async (req) => {
    const { categoryId } = z
      .object({ categoryId: z.string().optional() })
      .parse(req.query);
    const tree = await resolvedSoundTree();
    const collections = categoryId
      ? tree.collections.filter((c) => c.row.categoryId === categoryId)
      : tree.collections;

    return {
      collections: collections.map((c) =>
        withPending(
          serializeCollection(
            {
              ...c.row,
              _count: { tracks: tree.tracks.filter((t) => t.row.collectionId === c.row.id).length },
            },
            ADMIN_ACCESS,
          ),
          c.pending,
        ),
      ),
    };
  });

  app.get("/admin/collections/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const tree = await resolvedSoundTree();
    const collection = tree.collections.find((c) => c.row.id === id);
    if (!collection) throw ApiError.notFound("Collection not found");

    const tracks = tree.tracks
      .filter((t) => t.row.collectionId === id)
      .map((t) => ({
        ...t.row,
        lyrics: tree.lyrics
          .filter((l) => l.row.trackId === t.row.id)
          .map((l) => ({ languageCode: String(l.row.languageCode) })),
        pending: t.pending,
      }));

    // trackCount comes from _count rather than the tracks array so the tracks
    // are serialized once, with their own pending markers attached.
    return {
      collection: withPending(
        {
          ...serializeCollection({ ...collection.row, _count: { tracks: tracks.length } }, ADMIN_ACCESS),
          tracks: tracks.map((t) => withPending(serializeTrack(t, ADMIN_ACCESS, collection.row), t.pending)),
        },
        collection.pending,
      ),
    };
  });

  app.post("/admin/collections", adminOnly, async (req) => {
    const body = collectionBody.parse(req.body);
    const staged = await stageCreate<SoundCollection>("SOUND_COLLECTION", body, actor(req));
    return { collection: withPending(serializeCollection(staged.row, ADMIN_ACCESS), staged.pending) };
  });

  app.patch("/admin/collections/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = collectionBody.partial().parse(req.body);
    const staged = await stageUpdate<SoundCollection>("SOUND_COLLECTION", id, body, actor(req));
    return { collection: withPending(serializeCollection(staged.row, ADMIN_ACCESS), staged.pending) };
  });

  app.delete("/admin/collections/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    await stageDelete("SOUND_COLLECTION", id, actor(req));
    return { ok: true };
  });

  app.post("/admin/collections/reorder", adminOnly, async (req) => {
    const { ids } = reorderBody.parse(req.body);
    await stageReorder("SOUND_COLLECTION", ids, actor(req));
    return { ok: true };
  });

  // ---- Teachers ----
  // Shared across collections, so they are managed on their own page and picked
  // per track. trackCount is over the tracks as they will stand after publish
  // (staged deletes excluded), so it says what a delete would leave without one.
  app.get("/admin/teachers", adminOnly, async () => {
    const [teachers, tracks] = await Promise.all([
      prisma.soundTeacher.findMany(),
      prisma.soundTrack.findMany(),
    ]);
    const resolvedTracks = (await resolveMany<SoundTrack>("SOUND_TRACK", tracks, { sort: false }))
      .filter((t) => t.pending?.op !== "DELETE");
    const resolved = await resolveMany<SoundTeacher>("SOUND_TEACHER", teachers, { sort: false });
    return {
      teachers: resolved
        .sort((a, b) => a.row.name.localeCompare(b.row.name))
        .map((t) =>
          withPending(
            {
              ...serializeTeacher(t.row),
              trackCount: resolvedTracks.filter((r) => r.row.teacherId === t.row.id).length,
            },
            t.pending,
          ),
        ),
    };
  });

  app.post("/admin/teachers", adminOnly, async (req) => {
    const body = teacherBody.parse(req.body);
    const staged = await stageCreate<SoundTeacher>("SOUND_TEACHER", body, actor(req));
    return { teacher: withPending(serializeTeacher(staged.row), staged.pending) };
  });

  app.patch("/admin/teachers/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = teacherBody.partial().parse(req.body);
    const staged = await stageUpdate<SoundTeacher>("SOUND_TEACHER", id, body, actor(req));
    return { teacher: withPending(serializeTeacher(staged.row), staged.pending) };
  });

  app.delete("/admin/teachers/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    await stageDelete("SOUND_TEACHER", id, actor(req));
    return { ok: true };
  });

  // ---- Tracks ----
  app.post("/admin/tracks", adminOnly, async (req) => {
    const body = trackBody.parse(req.body);
    const staged = await stageCreate<SoundTrack>("SOUND_TRACK", body, actor(req));
    return { track: withPending(serializeTrack(staged.row, ADMIN_ACCESS, null), staged.pending) };
  });

  app.patch("/admin/tracks/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = trackBody.partial().parse(req.body);
    const staged = await stageUpdate<SoundTrack>("SOUND_TRACK", id, body, actor(req));
    return { track: withPending(serializeTrack(staged.row, ADMIN_ACCESS, null), staged.pending) };
  });

  app.delete("/admin/tracks/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    await stageDelete("SOUND_TRACK", id, actor(req));
    return { ok: true };
  });

  app.post("/admin/tracks/reorder", adminOnly, async (req) => {
    const { ids } = reorderBody.parse(req.body);
    await stageReorder("SOUND_TRACK", ids, actor(req));
    return { ok: true };
  });

  // Audio upload (multipart). The bytes land immediately - they are inert until
  // a row points at them - but attaching the path to the track is staged, so the
  // audio under a track people are listening to only changes on publish.
  app.post("/admin/tracks/:id/audio", adminOnly, async (req: FastifyRequest) => {
    const { id } = idParam.parse(req.params);
    const track = await resolveOne<SoundTrack>("SOUND_TRACK", id);
    if (!track) throw ApiError.notFound("Track not found");

    const file = await requireUploadedFile(req, MEDIA_RULES.audio.maxBytes);
    const relPath = await saveUploadedMedia(file, "audio", "audio");
    // No unlink of the replaced file, deliberately: prisma/seed.ts assigns audio
    // round-robin from three shared files, so many tracks point at the same path -
    // and /media/audio/global-pause.mp3 is also PauseConfig's default. Deleting on
    // replace would silence other tracks and the nightly Global Pause.
    const staged = await stageUpdate<SoundTrack>(
      "SOUND_TRACK",
      id,
      { audioPath: relPath },
      actor(req),
    );
    return { track: withPending(serializeTrack(staged.row, ADMIN_ACCESS, null), staged.pending) };
  });

  // ---- Lyrics ----
  app.get("/admin/tracks/:id/lyrics", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const resolved = await resolveMany<TrackLyrics>(
      "TRACK_LYRICS",
      await prisma.trackLyrics.findMany({ where: { trackId: id } }),
      { filter: (row) => row.trackId === id, sort: false },
    );
    return {
      lyrics: resolved.map((l) => withPending(serializeLyrics(l.row), l.pending)),
    };
  });

  // Lyrics are addressed by (track, language) rather than by id, so the staged
  // upsert matches on that pair across live rows AND pending creates.
  app.put("/admin/tracks/:id/lyrics", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = z
      .object({ languageCode: z.string().trim().min(2), content: z.string() })
      .parse(req.body);

    const track = await resolveOne<SoundTrack>("SOUND_TRACK", id);
    if (!track) throw ApiError.notFound("Track not found");

    const staged = await stageUpsertBy<TrackLyrics>(
      "TRACK_LYRICS",
      (row) => row.trackId === id && row.languageCode === body.languageCode,
      { trackId: id, languageCode: body.languageCode, content: body.content },
      { content: body.content },
      actor(req),
    );
    return { lyrics: withPending(serializeLyrics(staged.row), staged.pending) };
  });

  app.delete("/admin/tracks/:id/lyrics/:lang", adminOnly, async (req) => {
    const { id, lang } = z
      .object({ id: z.string(), lang: z.string() })
      .parse(req.params);
    await stageDeleteBy(
      "TRACK_LYRICS",
      (row) => row.trackId === id && row.languageCode === lang,
      actor(req),
    );
    return { ok: true };
  });

  // ---- Remote config ----
  //
  // Switches the apps read without a release. Staged and published like any
  // other content; GET /onboarding/config only ever sees the live row.

  app.get("/admin/remote-config", adminOnly, async () => {
    // Materialises the singleton with its schema defaults, as the pause config
    // does — infrastructure, not an admin edit, and the defaults are the
    // shipped behaviour either way.
    await prisma.remoteConfig.upsert({ where: { id: 1 }, update: {}, create: { id: 1 } });
    const resolved = await resolveOne<RemoteConfig>("REMOTE_CONFIG", "1");
    return {
      config: withPending(resolved!.row, resolved!.pending),
      // Whether this server can send reset email, so the admin can warn before
      // "Forgot password?" is switched on for a code that would never arrive.
      emailConfigured: mailer !== null,
    };
  });

  app.put("/admin/remote-config", adminOnly, async (req) => {
    const body = remoteConfigBody.parse(req.body);
    const staged = await stageSingleton<RemoteConfig>("REMOTE_CONFIG", body, actor(req));
    return { config: withPending(staged.row, staged.pending) };
  });

  // ---- Global Pause ----

  app.get("/admin/pause/config", adminOnly, async () => {
    // Materialises the singleton with its schema defaults if it has never been
    // saved; that is infrastructure, not an admin content edit.
    await prisma.pauseConfig.upsert({ where: { id: 1 }, update: {}, create: { id: 1 } });
    const resolved = await resolveOne<PauseConfig>("PAUSE_CONFIG", "1");
    return { config: withPending(resolved!.row, resolved!.pending) };
  });

  app.put("/admin/pause/config", adminOnly, async (req) => {
    const body = pauseConfigBody.parse(req.body);

    // The meditation phase runs meditationStart → meditationStart + this, so
    // the track's real length *is* the length of the event. Measured here
    // rather than taken on trust: the browser's metadata read is a hint that
    // quietly returns nothing for some containers, and a nights-long silent
    // disagreement between the window and the track is what this replaces.
    const measured = await readAudioDurationSeconds(body.meditationAudioPath);
    const meditationDurationSeconds = measured ?? body.meditationDurationSeconds;
    if (meditationDurationSeconds == null) {
      throw ApiError.badRequest(
        `Couldn't read the length of "${body.meditationAudioPath}" — send meditationDurationSeconds alongside it.`,
        "meditation_duration_unknown",
      );
    }

    // A longer track can overrun some sessions' windows and not others, so the
    // new length is judged against every session, not against one. Checked here
    // for a clear error while typing, and again at publish, because a staged
    // schedule can sit for days before it is applied.
    await assertScheduleValid({ meditationDurationSeconds });

    // Fuku's lounge set runs lobbyStart → lobbyStart + this, and the lounge and
    // the home card that opens it both light their ON AIR badge off it. Measured
    // for the same reason as the meditation's: a typed number outlives the file.
    const measuredLobby = await readAudioDurationSeconds(body.lobbyAudioPath);
    const lobbyDurationSeconds = measuredLobby ?? body.lobbyDurationSeconds;
    if (lobbyDurationSeconds == null) {
      throw ApiError.badRequest(
        `Couldn't read the length of "${body.lobbyAudioPath}" — send lobbyDurationSeconds alongside it.`,
        "lobby_duration_unknown",
      );
    }

    // The measured lengths are what get staged, so publishing applies the numbers
    // the files actually hold rather than whatever the form last showed.
    const staged = await stageSingleton<PauseConfig>(
      "PAUSE_CONFIG",
      { ...body, lobbyDurationSeconds, meditationDurationSeconds },
      actor(req),
    );
    return { config: withPending(staged.row, staged.pending) };
  });

  // Session times — when the Global Pause happens, every day.
  app.get("/admin/pause/slots", adminOnly, async () => {
    // `sort: false` because resolveMany orders by displayOrder, which sessions
    // deliberately do not have: their order is the clock.
    const resolved = await resolveMany<PauseSlot>(
      "PAUSE_SLOT",
      await prisma.pauseSlot.findMany(),
      { sort: false },
    );
    const slots = resolved
      .slice()
      .sort((a, b) => a.row.meditationStart.localeCompare(b.row.meditationStart));
    return { slots: slots.map((s) => withPending(s.row, s.pending)) };
  });

  app.post("/admin/pause/slots", adminOnly, async (req) => {
    const body = pauseSlotBody.parse(req.body);
    // A staged create needs an id before it can be validated alongside the
    // others; stageCreate mints its own, so this one is only for the check.
    await assertScheduleValid({ slot: { ...body, id: "__new__" } });
    const staged = await stageCreate<PauseSlot>("PAUSE_SLOT", body, actor(req));
    return { slot: withPending(staged.row, staged.pending) };
  });

  app.patch("/admin/pause/slots/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = pauseSlotBody.partial().parse(req.body);
    const current = await resolveOne<PauseSlot>("PAUSE_SLOT", id);
    if (!current) throw ApiError.notFound("Session time not found");
    await assertScheduleValid({ slot: { ...current.row, ...body, id } });
    const staged = await stageUpdate<PauseSlot>("PAUSE_SLOT", id, body, actor(req));
    return { slot: withPending(staged.row, staged.pending) };
  });

  app.delete("/admin/pause/slots/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    // Catches the last one: scheduleProblems refuses an empty schedule, because
    // a Global Pause with no session times is not a state the product has.
    await assertScheduleValid({ removeSlotId: id });
    await stageDelete("PAUSE_SLOT", id, actor(req));
    return { ok: true };
  });

  // Welcome messages
  app.get("/admin/pause/welcome-messages", adminOnly, async () => {
    const resolved = await resolveMany<PauseWelcomeMessage>(
      "PAUSE_WELCOME_MESSAGE",
      await prisma.pauseWelcomeMessage.findMany(),
    );
    return { messages: resolved.map((m) => withPending(m.row, m.pending)) };
  });

  app.post("/admin/pause/welcome-messages", adminOnly, async (req) => {
    const body = welcomeMessageBody.parse(req.body);
    const staged = await stageCreate<PauseWelcomeMessage>(
      "PAUSE_WELCOME_MESSAGE",
      body,
      actor(req),
    );
    return { message: withPending(staged.row, staged.pending) };
  });

  app.patch("/admin/pause/welcome-messages/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = welcomeMessageBody.partial().parse(req.body);
    const staged = await stageUpdate<PauseWelcomeMessage>(
      "PAUSE_WELCOME_MESSAGE",
      id,
      body,
      actor(req),
    );
    return { message: withPending(staged.row, staged.pending) };
  });

  app.delete("/admin/pause/welcome-messages/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    await stageDelete("PAUSE_WELCOME_MESSAGE", id, actor(req));
    return { ok: true };
  });

  app.post("/admin/pause/welcome-messages/reorder", adminOnly, async (req) => {
    const { ids } = reorderBody.parse(req.body);
    await stageReorder("PAUSE_WELCOME_MESSAGE", ids, actor(req));
    return { ok: true };
  });

  // Intentions
  app.get("/admin/pause/intentions", adminOnly, async () => {
    const resolved = await resolveMany<PauseIntentionOption>(
      "PAUSE_INTENTION",
      await prisma.pauseIntentionOption.findMany(),
    );
    return { intentions: resolved.map((i) => withPending(i.row, i.pending)) };
  });

  app.post("/admin/pause/intentions", adminOnly, async (req) => {
    const body = intentionBody.parse(req.body);
    const staged = await stageCreate<PauseIntentionOption>("PAUSE_INTENTION", body, actor(req));
    return { intention: withPending(staged.row, staged.pending) };
  });

  app.patch("/admin/pause/intentions/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = intentionBody.partial().parse(req.body);
    const staged = await stageUpdate<PauseIntentionOption>(
      "PAUSE_INTENTION",
      id,
      body,
      actor(req),
    );
    return { intention: withPending(staged.row, staged.pending) };
  });

  app.delete("/admin/pause/intentions/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    await stageDelete("PAUSE_INTENTION", id, actor(req));
    return { ok: true };
  });

  app.post("/admin/pause/intentions/reorder", adminOnly, async (req) => {
    const { ids } = reorderBody.parse(req.body);
    await stageReorder("PAUSE_INTENTION", ids, actor(req));
    return { ok: true };
  });

  // Peace message moderation (publish-first; moderation hides after the fact).
  // `reportCount` is the reports no admin has reviewed yet, the ones the hide
  // threshold and the queue act on; `totalReportCount` includes reviewed ones.
  // `reported=true` is the review queue: messages with unreviewed reports only,
  // most unreviewed reports first. `reasons` splits `reportCount` by what the
  // reporters chose, and `authorSuspended` is the author's standing, so the
  // admin can act on the author from the message itself.
  app.get("/admin/pause/messages", adminOnly, async (req) => {
    const query = z
      .object({
        status: z.enum(["PUBLISHED", "HIDDEN"]).optional(),
        pauseDate: z.string().optional(),
        reported: z.enum(["true", "false"]).optional(),
      })
      .parse(req.query);
    const reported = query.reported === "true";
    const unreviewed = { reviewedAt: null };
    const rows = await prisma.peaceMessage.findMany({
      where: {
        ...(query.status ? { status: query.status } : {}),
        ...(query.pauseDate ? { pauseDate: query.pauseDate } : {}),
        ...(reported ? { reports: { some: unreviewed } } : {}),
      },
      // Prisma can't order by a filtered relation count, so the queue is
      // ranked below; it holds only what still awaits a decision.
      orderBy: { createdAt: "desc" },
      include: {
        _count: { select: { reports: { where: unreviewed } } },
        user: { select: { suspendedAt: true } },
      },
      ...(reported ? {} : { take: 200 }),
    });
    const ids = rows.map((r) => r.id);
    const [totals, byReason] = await Promise.all([
      prisma.peaceMessageReport.groupBy({
        by: ["messageId"],
        where: { messageId: { in: ids } },
        _count: { _all: true },
      }),
      prisma.peaceMessageReport.groupBy({
        by: ["messageId", "reason"],
        where: { messageId: { in: ids }, ...unreviewed },
        _count: { _all: true },
      }),
    ]);
    const totalById = new Map(totals.map((t) => [t.messageId, t._count._all]));
    type ReasonCounts = Record<PeaceMessageReportReason, number>;
    const noReasons = (): ReasonCounts =>
      Object.fromEntries(
        Object.values(PeaceMessageReportReason).map((r) => [r, 0]),
      ) as ReasonCounts;
    const reasonsById = new Map<string, ReasonCounts>();
    for (const { messageId, reason, _count } of byReason) {
      const reasons = reasonsById.get(messageId) ?? noReasons();
      reasons[reason] = _count._all;
      reasonsById.set(messageId, reasons);
    }
    const messages = rows.map(({ _count, user, ...message }) => ({
      ...message,
      reportCount: _count.reports,
      totalReportCount: totalById.get(message.id) ?? 0,
      reasons: reasonsById.get(message.id) ?? noReasons(),
      authorSuspended: user?.suspendedAt != null,
    }));
    if (reported) {
      // Stable sort: equal counts keep newest first.
      messages.sort((a, b) => b.reportCount - a.reportCount);
    }
    return { messages: messages.slice(0, 200) };
  });

  // How many messages await a decision: the sidebar badge polls this, so it
  // stays a single count rather than the queue itself.
  app.get("/admin/pause/messages/review-count", adminOnly, async () => {
    const count = await prisma.peaceMessage.count({
      where: { reports: { some: { reviewedAt: null } } },
    });
    return { count };
  });

  // Deliberately NOT staged: this hides user-posted content during a live event,
  // where waiting for someone to remember to publish is the wrong behaviour.
  // Publish or Hide is the admin's decision, so it settles every report still
  // outstanding: a restored message needs a fresh threshold of new reporters
  // to be hidden again, and either way it leaves the review queue. Reporters
  // still never see what they reported.
  app.patch("/admin/pause/messages/:id", adminOnly, async (req) => {
    const { id } = idParam.parse(req.params);
    const body = z
      .object({ status: z.enum(["PUBLISHED", "HIDDEN"]) })
      .parse(req.body);
    const [message] = await prisma.$transaction([
      prisma.peaceMessage.update({
        where: { id },
        data: { status: body.status },
      }),
      prisma.peaceMessageReport.updateMany({
        where: { messageId: id, reviewedAt: null },
        data: { reviewedAt: new Date() },
      }),
    ]);
    return { message };
  });

  // Reflection stats: intention + mood counts per pause night.
  app.get("/admin/pause/stats", adminOnly, async (req) => {
    const { days } = z
      .object({ days: z.coerce.number().int().positive().max(90).default(7) })
      .parse(req.query);
    const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const reflections = await prisma.pauseReflection.findMany({
      where: { createdAt: { gte: since } },
      select: { pauseDate: true, intention: true, mood: true },
    });

    const byDate: Record<
      string,
      { intentions: Record<string, number>; moods: Record<string, number>; total: number }
    > = {};
    for (const r of reflections) {
      const bucket = (byDate[r.pauseDate] ??= { intentions: {}, moods: {}, total: 0 });
      bucket.total += 1;
      if (r.intention) bucket.intentions[r.intention] = (bucket.intentions[r.intention] ?? 0) + 1;
      if (r.mood) bucket.moods[r.mood] = (bucket.moods[r.mood] ?? 0) + 1;
    }
    return { days, byDate };
  });
}
