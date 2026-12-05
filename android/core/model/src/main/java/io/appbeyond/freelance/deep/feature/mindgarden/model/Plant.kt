package io.appbeyond.freelance.deep.feature.mindgarden.model

import io.appbeyond.freelance.deep.feature.premium.model.AccessTier
import kotlinx.serialization.Serializable

/**
 * A plant from the admin-managed catalog — the thing sunlight grows. The
 * user's selected plant plus its banked sunlight derive [GardenGrowth];
 * unselected plants keep their own sunlight and resume where they left off.
 *
 * Ported from Deep/Deep/Features/MindGarden/Models/Plant.swift. [palette]
 * stays the server's raw name (`ArtworkPalette` is a UI type on both
 * platforms); the UI maps it, falling back to mist for anything unknown.
 * `@Serializable` for the garden store's persisted blob — see [PlantStage].
 */
@Serializable
data class Plant(
  val id: String,
  val name: String,
  val tagline: String,
  /** Picker card art. */
  val imageUrl: String? = null,
  /** The artwork palette's raw name, e.g. "mist", "bloom", "veil". */
  val palette: String = DEFAULT_PALETTE,
  /** The growth ladder in evolution order; thresholds strictly increasing
   * from 0. Validated server-side; the derivation tolerates anything. */
  val stages: List<PlantStage>,
  /** The tier that opens this plant: Free, DEEP Supporter or DEEP Premium.
   * Absent from a garden blob persisted before tiers existed: free, which is
   * harmless there, because the blob holds only the plant being grown, and
   * that plant is never locked. */
  val accessTier: AccessTier = AccessTier.Free,
  /** The server's verdict for this member — membership, or progress already
   * grown on it (grandfathered), so never true for a plant they grow. Null
   * when it never said (an older server, or a plant persisted before the
   * field existed), and only then does
   * [io.appbeyond.freelance.deep.feature.premium.model.PremiumGate] fall back
   * to [accessTier]. Read through the gate, never alone. */
  val isLocked: Boolean? = null,
) {
  companion object {
    /** The palette a plant without one (or with an unknown one) reads as. */
    const val DEFAULT_PALETTE = "mist"

    /** The oak as the seed data defines it (Seedling 0 / Young 200 / Mature
     * 700, the cumulative reading of the old 200/500 ladder). Mascot art and
     * hero video come from the server in the live app, so the fixture's stay
     * null — the garden home falls back to the bundled mature-oak loop (see
     * [GardenHeroMedia]). */
    val oakFixture = Plant(
      id = "oak",
      name = "Oak",
      tagline = "Steady, patient strength",
      palette = "mist",
      stages = listOf(
        PlantStage(id = "oak-stage-0", name = "Oak Seedling", threshold = 0),
        PlantStage(id = "oak-stage-1", name = "Young Oak", threshold = 200),
        PlantStage(id = "oak-stage-2", name = "Mature Oak", threshold = 700),
      ),
    )

    val sakuraFixture = Plant(
      id = "sakura",
      name = "Sakura",
      tagline = "Beauty in every passing season",
      palette = "bloom",
      stages = listOf(
        PlantStage(id = "sakura-stage-0", name = "Sakura Sprout", threshold = 0),
        PlantStage(id = "sakura-stage-1", name = "Budding Sakura", threshold = 150),
        PlantStage(id = "sakura-stage-2", name = "Blossoming Sakura", threshold = 450),
        PlantStage(id = "sakura-stage-3", name = "Full-Bloom Sakura", threshold = 900),
      ),
    )

    val lotusFixture = Plant(
      id = "lotus",
      name = "Lotus",
      tagline = "Calm rising from still water",
      palette = "veil",
      stages = listOf(
        PlantStage(id = "lotus-stage-0", name = "Lotus Seed", threshold = 0),
        PlantStage(id = "lotus-stage-1", name = "Rising Lotus", threshold = 250),
        PlantStage(id = "lotus-stage-2", name = "Open Lotus", threshold = 600),
      ),
    )

    /** A DEEP Premium plant, for previews and tests of the locked state. */
    val moonflowerFixture = Plant(
      id = "moonflower",
      name = "Moonflower",
      tagline = "Opens quietly after dark",
      palette = "dusk",
      stages = listOf(
        PlantStage(id = "moonflower-stage-0", name = "Moonflower Bud", threshold = 0),
        PlantStage(id = "moonflower-stage-1", name = "Opening Moonflower", threshold = 300),
        PlantStage(id = "moonflower-stage-2", name = "Moonflower in Bloom", threshold = 800),
      ),
      accessTier = AccessTier.Premium,
    )

    /** A DEEP Supporter plant, for previews and tests of the Supporter lock. */
    val fernFixture = Plant(
      id = "fern",
      name = "Fern",
      tagline = "Unfurls a little every day",
      palette = "mist",
      stages = listOf(
        PlantStage(id = "fern-stage-0", name = "Fern Fiddlehead", threshold = 0),
        PlantStage(id = "fern-stage-1", name = "Unfurling Fern", threshold = 250),
        PlantStage(id = "fern-stage-2", name = "Lush Fern", threshold = 650),
      ),
      accessTier = AccessTier.Supporter,
    )

    /** The mock catalog — the four seeded slugs minus premium, matching what
     * `GET /garden/plants` served in seed data before premium plants were
     * listed (locked) for everyone. */
    val fixtures: List<Plant> = listOf(oakFixture, sakuraFixture, lotusFixture)

    /** The mock catalog with a DEEP Premium plant in it. */
    val fixturesWithPremium: List<Plant> = fixtures + moonflowerFixture

    /** The mock catalog with a DEEP Supporter plant and a DEEP Premium plant in it. */
    val fixturesWithPaid: List<Plant> = fixtures + fernFixture + moonflowerFixture
  }
}
