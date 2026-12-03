import type { FastifyInstance } from "fastify";
import { z } from "zod";
import { prisma } from "../prisma.js";
import { ApiError } from "../lib/errors.js";
import { requireAuth } from "../auth/middleware.js";
import { requestTimezone, rememberTimezone, userDayKey } from "../lib/clientDay.js";
import { isFutureDayKey, isNoteWithinLimit, isValidDayKey, normalizeNote } from "../lib/moodDay.js";
import { serializeMoodEntry } from "../lib/serialize.js";

// Mood check-in: one tone (and optional few words) per member per local day.
// A PUT replaces both fields, and there is deliberately no delete.

const params = z.object({
  dayKey: z.string().refine(isValidDayKey, { message: "dayKey must be a real YYYY-MM-DD date" }),
});

const body = z.object({
  tone: z.enum(["heavy", "tender", "steady", "light", "bright"]),
  note: z
    .string()
    .nullish()
    .transform(normalizeNote)
    .refine((n) => n === null || isNoteWithinLimit(n), { message: "note is too long" }),
});

export async function moodRoutes(app: FastifyInstance) {
  app.get("/me/moods", { preHandler: requireAuth }, async (req) => {
    const entries = await prisma.moodEntry.findMany({
      where: { userId: req.auth!.sub },
      orderBy: { dayKey: "asc" },
    });
    return { entries: entries.map(serializeMoodEntry) };
  });

  app.put("/me/moods/:dayKey", { preHandler: requireAuth }, async (req) => {
    const { dayKey } = params.parse(req.params);
    const { tone, note } = body.parse(req.body);
    const userId = req.auth!.sub;

    const user = await prisma.user.findUnique({ where: { id: userId }, select: { timezone: true } });
    const tz = requestTimezone(req, user?.timezone);
    rememberTimezone(userId, tz, user?.timezone);
    // Real time, not resolveNow(): the dev Global Pause loop replays another
    // day's instant, which would refuse a member's actual today.
    if (isFutureDayKey(dayKey, userDayKey(new Date(), tz))) {
      throw ApiError.unprocessable("That day has not arrived yet", "mood_day_in_future");
    }

    const entry = await prisma.moodEntry.upsert({
      where: { userId_dayKey: { userId, dayKey } },
      create: { userId, dayKey, tone, note },
      update: { tone, note },
    });
    return { entry: serializeMoodEntry(entry) };
  });
}
