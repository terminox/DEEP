import { test } from "node:test";
import assert from "node:assert/strict";
import type { ContentDraft, DraftEntity, DraftOp } from "@prisma/client";
import { serializeCollection } from "../src/lib/serialize.js";
import { LOCKED_ACCESS } from "../src/lib/premiumContent.js";
import { withRequiredAncestors } from "../src/lib/drafts/publish.js";
import { PUBLISH_ORDER, refKey, teacherBody, trackBody } from "../src/lib/drafts/registry.js";

const T0 = new Date("2026-01-01T00:00:00.000Z");

function teacher(id: string, name: string) {
  return { id, name, bio: null, imageUrl: `/media/uploads/images/${id}.jpg`, createdAt: T0, updatedAt: T0 };
}

function track(id: string, t: ReturnType<typeof teacher> | null) {
  return {
    id,
    collectionId: "english",
    title: `Track ${id}`,
    durationSeconds: 200,
    kind: "GUIDED" as const,
    audioPath: `/media/audio/${id}.mp3`,
    displayOrder: 0,
    accessTier: "FREE" as const,
    isPremium: false,
    isActive: true,
    teacherId: t?.id ?? null,
    teacher: t,
    createdAt: T0,
    updatedAt: T0,
  };
}

function collection(tracks: ReturnType<typeof track>[]) {
  return {
    id: "english",
    categoryId: "deep-teacher",
    title: "English Sessions",
    subtitle: "Meditation teachings",
    palette: "mist",
    imageUrl: null,
    displayOrder: 0,
    accessTier: "FREE" as const,
    isPremium: false,
    isActive: true,
    createdAt: T0,
    updatedAt: T0,
    tracks,
  };
}

const michael = teacher("michael", "V. Michael");
const nick = teacher("nick", "V. Nick");

test("a collection lists each teacher once, in the order their first track appears", () => {
  const out = serializeCollection(
    collection([track("a", nick), track("b", null), track("c", michael), track("d", nick)]),
    LOCKED_ACCESS,
  );
  assert.deepEqual(out.teachers?.map((t) => t.name), ["V. Nick", "V. Michael"]);
  assert.deepEqual(out.tracks?.map((t) => t.teacherId), ["nick", null, "michael", "nick"]);
});

test("a teacher's portrait is served absolute, like every other media path", () => {
  const out = serializeCollection(collection([track("a", michael)]), LOCKED_ACCESS);
  assert.match(out.teachers![0]!.imageUrl ?? "", /^https?:\/\/.+\/media\/uploads\/images\/michael\.jpg$/);
});

test("a collection with no teacher on any track has an empty teacher list", () => {
  // Empty, not missing: the app reads [] as "no teacher row" without guessing.
  const out = serializeCollection(collection([track("a", null), track("b", null)]), LOCKED_ACCESS);
  assert.deepEqual(out.teachers, []);
});

test("teachers come only from the tracks served, so hiding a track can drop its teacher", () => {
  // The query filters hidden tracks out before serializing; what is left is all
  // the serializer sees.
  const out = serializeCollection(collection([track("a", michael)]), LOCKED_ACCESS);
  assert.deepEqual(out.teachers?.map((t) => t.id), ["michael"]);
});

test("a track may clear its teacher, and a teacher needs a name", () => {
  assert.equal(trackBody.partial().parse({ teacherId: null }).teacherId, null);
  assert.equal(teacherBody.safeParse({ name: "  " }).success, false);
  assert.equal(teacherBody.safeParse({ name: "V. Nick", bio: null, imageUrl: null }).success, true);
});

// ---- Publishing ----

function draft(
  entity: DraftEntity,
  entityId: string,
  op: DraftOp,
  parentKey: string | null = null,
  patch: Record<string, unknown> | null = null,
): ContentDraft {
  return {
    id: `${entity}-${entityId}`,
    entity,
    entityId,
    op,
    patch: patch as ContentDraft["patch"],
    baseVersion: null,
    label: entityId,
    parentKey,
    authorId: "admin",
    createdAt: new Date(0),
    updatedAt: new Date(0),
  };
}

function index(drafts: ContentDraft[]) {
  return new Map(drafts.map((d) => [refKey({ entity: d.entity, entityId: d.entityId }), d]));
}

test("publishing a track pulls in the new teacher it names", () => {
  // Otherwise the track's foreign key points at a teacher row that does not exist yet.
  const drafts = [
    draft("SOUND_TEACHER", "nick", "CREATE", null, { name: "V. Nick" }),
    draft("SOUND_TRACK", "trk", "UPDATE", "SOUND_COLLECTION:english", { teacherId: "nick" }),
  ];
  const { resolved, added } = withRequiredAncestors(new Set(["SOUND_TRACK:trk"]), index(drafts));
  assert.deepEqual([...resolved].sort(), ["SOUND_TEACHER:nick", "SOUND_TRACK:trk"]);
  assert.deepEqual(added, ["SOUND_TEACHER:nick"]);
});

test("a live teacher with an unrelated edit staged is not dragged along", () => {
  const drafts = [
    draft("SOUND_TEACHER", "nick", "UPDATE", null, { bio: "New bio" }),
    draft("SOUND_TRACK", "trk", "UPDATE", "SOUND_COLLECTION:english", { teacherId: "nick" }),
  ];
  const { resolved } = withRequiredAncestors(new Set(["SOUND_TRACK:trk"]), index(drafts));
  assert.deepEqual([...resolved], ["SOUND_TRACK:trk"]);
});

test("publishing a teacher does not publish the tracks that name it", () => {
  // The reference runs track -> teacher only; a teacher can go live on its own.
  const drafts = [
    draft("SOUND_TEACHER", "nick", "CREATE", null, { name: "V. Nick" }),
    draft("SOUND_TRACK", "trk", "UPDATE", "SOUND_COLLECTION:english", { teacherId: "nick" }),
  ];
  const { resolved } = withRequiredAncestors(new Set(["SOUND_TEACHER:nick"]), index(drafts));
  assert.deepEqual([...resolved], ["SOUND_TEACHER:nick"]);
});

test("teachers publish before the tracks that point at them", () => {
  assert.ok(PUBLISH_ORDER.indexOf("SOUND_TEACHER") < PUBLISH_ORDER.indexOf("SOUND_TRACK"));
});

test("tracks and collections carry isActive, so the admin's Hide/Show reflects the row", () => {
  const hidden = { ...track("h", null), isActive: false };
  const out = serializeCollection({ ...collection([hidden]), isActive: false }, LOCKED_ACCESS);
  assert.equal(out.isActive, false);
  assert.equal(out.tracks?.[0]?.isActive, false);
});
