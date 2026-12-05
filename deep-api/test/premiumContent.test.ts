import { test } from "node:test";
import assert from "node:assert/strict";

// Same ordering trick as test/playlist.test.ts: env.ts parses process.env once
// at module load and serialize.ts reaches mediaUrl through it, so the base URL
// is pinned before the first dynamic import.
process.env.PUBLIC_BASE_URL = "https://deep.example.com";
const {
  ADMIN_ACCESS,
  LOCKED_ACCESS,
  isCollectionLocked,
  isPlantLocked,
  isTrackLocked,
  maxAccessTier,
  trackAccessTier,
} = await import("../src/lib/premiumContent.js");
const {
  serializeCategory,
  serializeCollection,
  serializeGarden,
  serializePlantWithStages,
  serializePlaylistItem,
  serializeTrack,
} = await import("../src/lib/serialize.js");

type Tier = "FREE" | "SUPPORTER" | "PREMIUM";
const TIERS: Tier[] = ["FREE", "SUPPORTER", "PREMIUM"];
const RANK: Record<Tier, number> = { FREE: 0, SUPPORTER: 1, PREMIUM: 2 };
const as = (tier: Tier) => ({ tier });
const MEMBER = as("PREMIUM");
const NON_MEMBER = LOCKED_ACCESS;
const T0 = new Date("2026-01-01T00:00:00.000Z");

function collection(id: string, accessTier: Tier) {
  return {
    id,
    categoryId: "cat1",
    title: `Collection ${id}`,
    subtitle: "Recorded at dawn",
    palette: "mist",
    imageUrl: `/media/uploads/images/${id}.jpg`,
    accessTier,
    isActive: true,
    displayOrder: 0,
    createdAt: T0,
    updatedAt: T0,
  };
}

function track(id: string, collectionId: string, accessTier: Tier) {
  return {
    id,
    collectionId,
    title: `Track ${id}`,
    durationSeconds: 245,
    kind: "GUIDED" as const,
    audioPath: `/media/audio/${id}.mp3`,
    displayOrder: 0,
    accessTier,
    isActive: true,
    createdAt: T0,
    updatedAt: T0,
    lyrics: [{ languageCode: "en" }, { languageCode: "th" }],
  };
}

// ---- The rule ----

test("content opens iff the caller's tier is at or above it, for every pair", () => {
  for (const member of TIERS) {
    for (const content of TIERS) {
      const label = `${member} caller, ${content} content`;
      const locked = RANK[member] < RANK[content];
      assert.equal(isCollectionLocked({ accessTier: content }, as(member)), locked, label);
      assert.equal(isPlantLocked({ accessTier: content }, as(member), false), locked, label);
      assert.equal(
        isTrackLocked({ accessTier: content }, { accessTier: "FREE" }, as(member)),
        locked,
        label,
      );
    }
  }
});

test("a track needs the higher of its own tier and its collection's", () => {
  for (const own of TIERS) {
    for (const parent of TIERS) {
      const effective = RANK[own] >= RANK[parent] ? own : parent;
      assert.equal(trackAccessTier({ accessTier: own }, { accessTier: parent }), effective);
      for (const member of TIERS) {
        assert.equal(
          isTrackLocked({ accessTier: own }, { accessTier: parent }, as(member)),
          RANK[member] < RANK[effective],
          `${member} caller, track ${own} in collection ${parent}`,
        );
      }
    }
  }
  assert.equal(maxAccessTier("SUPPORTER", "PREMIUM"), "PREMIUM");
  assert.equal(maxAccessTier("SUPPORTER", "FREE"), "SUPPORTER");
});

test("a track with no parent at hand fails closed below the top tier", () => {
  assert.equal(isTrackLocked({ accessTier: "FREE" }, null, NON_MEMBER), true);
  assert.equal(isTrackLocked({ accessTier: "FREE" }, null, as("SUPPORTER")), true);
  assert.equal(isTrackLocked({ accessTier: "FREE" }, null, ADMIN_ACCESS), false);
});

test("a grown plant stays open to every tier (grandfathered)", () => {
  for (const member of TIERS) {
    for (const content of TIERS) {
      assert.equal(isPlantLocked({ accessTier: content }, as(member), true), false);
    }
  }
});

test("the shared access constants cannot be flipped at runtime", () => {
  assert.throws(() => {
    (LOCKED_ACCESS as { tier: Tier }).tier = "PREMIUM";
  });
  assert.equal(LOCKED_ACCESS.tier, "FREE");
  assert.equal(ADMIN_ACCESS.tier, "PREMIUM");
});

// ---- Serializers ----

test("a locked track withholds only its audio URL", () => {
  const free = collection("c1", "FREE");
  const locked = serializeTrack(track("t1", "c1", "PREMIUM"), NON_MEMBER, free);
  const open = serializeTrack(track("t1", "c1", "PREMIUM"), MEMBER, free);

  assert.equal(locked.audioUrl, null);
  assert.equal(locked.isLocked, true);
  assert.equal(locked.isPremium, true);
  assert.equal(locked.accessTier, "PREMIUM");
  assert.equal(open.audioUrl, "https://deep.example.com/media/audio/t1.mp3");
  assert.equal(open.isLocked, false);

  // Everything the lock UI renders is still there.
  const { audioUrl: _a, isLocked: _l, ...lockedRest } = locked;
  const { audioUrl: _b, isLocked: _m, ...openRest } = open;
  assert.deepEqual(lockedRest, openRest);
  assert.equal(locked.title, "Track t1");
  assert.equal(locked.durationSeconds, 245);
  assert.deepEqual(locked.lyricsLanguages, ["en", "th"]);
});

test("a premium collection locks its free tracks, and keeps its artwork and count", () => {
  const c = {
    ...collection("c1", "PREMIUM"),
    tracks: [track("t1", "c1", "FREE"), track("t2", "c1", "FREE")],
  };
  const out = serializeCollection(c, NON_MEMBER);

  assert.equal(out.isLocked, true);
  assert.equal(out.isPremium, true);
  assert.equal(out.imageUrl, "https://deep.example.com/media/uploads/images/c1.jpg");
  assert.equal(out.trackCount, 2);
  assert.deepEqual(out.tracks?.map((t) => [t.isLocked, t.audioUrl]), [
    [true, null],
    [true, null],
  ]);
});

test("a premium track in a free collection is locked on its own", () => {
  const c = {
    ...collection("c1", "FREE"),
    tracks: [track("free", "c1", "FREE"), track("paid", "c1", "PREMIUM")],
  };
  const out = serializeCollection(c, NON_MEMBER);

  assert.equal(out.isLocked, false);
  assert.deepEqual(
    out.tracks?.map((t) => [t.id, t.isLocked, t.audioUrl]),
    [
      ["free", false, "https://deep.example.com/media/audio/free.mp3"],
      ["paid", true, null],
    ],
  );
});

test("the admin view carries every URL", () => {
  const c = { ...collection("c1", "PREMIUM"), tracks: [track("t1", "c1", "PREMIUM")] };
  const out = serializeCategory(
    {
      id: "cat1",
      slug: "sleep",
      title: "Sleep",
      displayOrder: 0,
      isActive: true,
      createdAt: T0,
      updatedAt: T0,
      collections: [c],
    },
    ADMIN_ACCESS,
  );
  const t = out.collections?.[0]?.tracks?.[0];
  assert.equal(out.collections?.[0]?.isLocked, false);
  assert.equal(t?.isLocked, false);
  assert.equal(t?.audioUrl, "https://deep.example.com/media/audio/t1.mp3");
});

test("a kept track inherits its origin collection's lock", () => {
  const origin = collection("c1", "PREMIUM");
  const item = {
    id: "i1",
    playlistId: "p1",
    trackId: "t1",
    createdAt: T0,
    track: { ...track("t1", "c1", "FREE"), collection: origin },
  };
  const locked = serializePlaylistItem(item, NON_MEMBER);
  assert.equal(locked.track.isLocked, true);
  assert.equal(locked.track.audioUrl, null);
  assert.equal(locked.collection.isLocked, true);

  const open = serializePlaylistItem(item, MEMBER);
  assert.equal(open.track.audioUrl, "https://deep.example.com/media/audio/t1.mp3");
});

// ---- Plants ----

const lotus = {
  id: "lotus",
  name: "Lotus",
  tagline: "Opens slowly",
  imageUrl: "/media/garden/images/lotus.png",
  palette: "dusk",
  displayOrder: 0,
  accessTier: "PREMIUM" as const,
  isDefault: false,
  isActive: true,
  createdAt: T0,
  updatedAt: T0,
};
const seed = {
  id: "s1",
  plantId: "lotus",
  name: "Seed",
  displayOrder: 0,
  sunlightRequired: 0,
  mascotPath: null,
  mascotBgPath: null,
  heroVideoPath: null,
};

test("a locked plant is fully described, carrying isPremium, accessTier and isLocked", () => {
  const out = serializePlantWithStages({ ...lotus, stages: [seed] }, true);
  assert.equal(out.isPremium, true);
  assert.equal(out.accessTier, "PREMIUM");
  assert.equal(out.isLocked, true);
  assert.equal(out.name, "Lotus");
  assert.equal(out.imageUrl, "https://deep.example.com/media/garden/images/lotus.png");
  assert.equal(out.stages.length, 1);
});

test("the garden's own selected plant never serializes as locked", () => {
  const garden = serializeGarden(lotus, [seed], 12, { lotus: 12 });
  assert.equal(garden.selectedPlant.isPremium, true);
  assert.equal(garden.selectedPlant.isLocked, false);
});

// ---- DEEP Supporter on the wire ----

test("isPremium means 'not free' for store builds that predate tiers", () => {
  for (const tier of TIERS) {
    const c = serializeCollection(collection("c1", tier), NON_MEMBER);
    assert.equal(c.isPremium, tier !== "FREE", tier);
    assert.equal(c.accessTier, tier);
    const t = serializeTrack(track("t1", "c1", tier), NON_MEMBER, collection("c1", "FREE"));
    assert.equal(t.isPremium, tier !== "FREE", tier);
    assert.equal(t.accessTier, tier);
    const p = serializePlantWithStages({ ...lotus, accessTier: tier, stages: [seed] }, false);
    assert.equal(p.isPremium, tier !== "FREE", tier);
    assert.equal(p.accessTier, tier);
  }
});

test("a Supporter caller hears Supporter tracks, never Premium ones", () => {
  const c = {
    ...collection("c1", "FREE"),
    tracks: [track("free", "c1", "FREE"), track("sup", "c1", "SUPPORTER"), track("pro", "c1", "PREMIUM")],
  };
  const out = serializeCollection(c, as("SUPPORTER"));
  assert.deepEqual(
    out.tracks?.map((t) => [t.id, t.isLocked, t.audioUrl !== null]),
    [
      ["free", false, true],
      ["sup", false, true],
      ["pro", true, false],
    ],
  );
  // A Supporter collection locks its free tracks for a non-member only.
  const sc = { ...collection("c2", "SUPPORTER"), tracks: [track("t", "c2", "FREE")] };
  assert.equal(serializeCollection(sc, NON_MEMBER).tracks?.[0]?.isLocked, true);
  assert.equal(serializeCollection(sc, as("SUPPORTER")).tracks?.[0]?.isLocked, false);
});

// ---- Legacy isPremium column, kept one release for the pre-tier revision ----

const { withLegacyPremium } = await import("../src/lib/drafts/registry.js");

test("publish writes isPremium as accessTier != FREE, so the old revision never unlocks too much", () => {
  for (const tier of TIERS) {
    assert.deepEqual(withLegacyPremium({ title: "x", accessTier: tier }), {
      title: "x",
      accessTier: tier,
      isPremium: tier !== "FREE",
    });
  }
});

test("a staged isPremium key is never written, and a patch without accessTier leaves the column alone", () => {
  assert.deepEqual(withLegacyPremium({ title: "x" }), { title: "x" });
  assert.deepEqual(withLegacyPremium({ isPremium: true }), {}, "old-admin key dropped, not trusted");
  assert.deepEqual(withLegacyPremium({ isPremium: false, accessTier: "SUPPORTER" }), {
    accessTier: "SUPPORTER",
    isPremium: true,
  });
});
