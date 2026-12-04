// Reads one member's rows and feeds the pure passport builder.
//
// The reads run as one REPEATABLE READ batch so the plants, ledger and
// summaries all describe the same moment. A long-standing member has thousands
// of awards and sessions, so only the columns the builder reads are selected,
// and gifts and peace messages are aggregated in the database.
import { prisma } from "../../prisma.js";
import { currentLanguage } from "../requestLanguage.js";
import { translate } from "../translations.js";
import { buildPassport, resolveTimeZone, type PassportSnapshot } from "./record.js";

export async function loadPassport(
  userId: string,
  options: { requestTimezone: string; holderName?: string },
): Promise<PassportSnapshot | null> {
  const [user, progress, plants, awards, sessions, gifts, messages] = await prisma.$transaction(
    [
      prisma.user.findUnique({
        where: { id: userId },
        select: { displayName: true, timezone: true, createdAt: true, selectedPlantId: true },
      }),
      prisma.userPlantProgress.findMany({
        where: { userId },
        select: { plantId: true, sunlight: true },
      }),
      prisma.plant.findMany({
        where: {
          OR: [{ userProgress: { some: { userId } } }, { selectedBy: { some: { id: userId } } }],
        },
        select: {
          id: true,
          name: true,
          tagline: true,
          palette: true,
          stages: {
            orderBy: [{ displayOrder: "asc" }, { id: "asc" }],
            select: {
              id: true,
              name: true,
              displayOrder: true,
              sunlightRequired: true,
              mascotPath: true,
              mascotBgPath: true,
            },
          },
        },
      }),
      prisma.award.findMany({
        where: { userId },
        select: {
          id: true,
          kind: true,
          plantId: true,
          sunlight: true,
          dayKey: true,
          timezone: true,
          createdAt: true,
        },
      }),
      prisma.practiceSession.findMany({
        where: { userId },
        select: { durationSeconds: true, completedAt: true },
      }),
      prisma.heartSpend.groupBy({
        by: ["category"],
        where: { userId },
        _sum: { amount: true },
        _min: { createdAt: true },
        orderBy: { category: "asc" },
      }),
      prisma.peaceMessage.aggregate({
        where: { userId, status: "PUBLISHED" },
        _count: { _all: true },
        _min: { createdAt: true },
      }),
    ],
    { isolationLevel: "RepeatableRead" },
  );
  if (!user) return null;

  return buildPassport({
    locale: currentLanguage() ?? "en",
    timezone: resolveTimeZone(user.timezone, options.requestTimezone),
    holderName: options.holderName ?? user.displayName,
    memberSince: user.createdAt,
    selectedPlantId: user.selectedPlantId,
    plants: plants.map((plant) => ({
      id: plant.id,
      name: translate("PLANT", plant.id, "name", plant.name),
      tagline: translate("PLANT", plant.id, "tagline", plant.tagline),
      palette: plant.palette,
      stages: plant.stages.map((stage) => ({
        id: stage.id,
        name: translate("PLANT_STAGE", stage.id, "name", stage.name),
        displayOrder: stage.displayOrder,
        sunlightRequired: stage.sunlightRequired,
        artPath: stage.mascotPath ?? stage.mascotBgPath,
      })),
    })),
    progress,
    awards,
    sessions,
    gifts: gifts.map((g) => ({
      causeId: g.category,
      hearts: g._sum?.amount ?? 0,
      firstAt: g._min!.createdAt!,
    })),
    peaceMessages: { count: messages._count._all, firstAt: messages._min.createdAt },
  });
}
