package io.appbeyond.freelance.deep.feature.premium.model

import org.junit.jupiter.api.DisplayName
import org.junit.jupiter.api.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Whether DEEP Premium may be sold here over a Supporter membership. */
class PremiumUpgradeTest {

  private fun supporterBilledBy(store: String?) = ActiveEntitlement(DeepProduct.SUPPORTER_MONTHLY, store)

  private fun serverSupporter(store: String?) = ServerEntitlement.supporter.copy(store = store)

  @Test
  @DisplayName("A Supporter the App Store bills, or any store that isn't Play, can't be sold Premium here")
  fun otherStoresBlockTheSale() {
    for (store in listOf("APP_STORE", "MAC_APP_STORE", "STRIPE", "RC_BILLING", "AMAZON", "UNKNOWN_STORE")) {
      assertTrue(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, supporterBilledBy(store), null), store)
      assertTrue(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, null, serverSupporter(store)), store)
    }
  }

  @Test
  @DisplayName("A Supporter Play bills, a granted one, or a Test Store one is offered Premium")
  fun playGrantedAndTestStoreAreOffered() {
    for (store in listOf("PLAY_STORE", "PROMOTIONAL", "TEST_STORE")) {
      assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, supporterBilledBy(store), null), store)
      assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, null, serverSupporter(store)), store)
    }
  }

  @Test
  @DisplayName("The purchasing store's own entitlement wins over the server's account")
  fun storeEntitlementWins() {
    assertTrue(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, supporterBilledBy("APP_STORE"), serverSupporter("PLAY_STORE")))
    assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, supporterBilledBy("PLAY_STORE"), serverSupporter("APP_STORE")))
    // A store entitlement with no store named defers to the server.
    assertTrue(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, supporterBilledBy(null), serverSupporter("APP_STORE")))
  }

  @Test
  @DisplayName("Nothing known against the sale offers Premium; a server answer that isn't Supporter says nothing")
  fun unknownBillingIsOffered() {
    assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, null, null))
    assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, null, serverSupporter(null)))
    assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Supporter, null, ServerEntitlement.lapsed.copy(store = "APP_STORE")))
  }

  @Test
  @DisplayName("Only a Supporter is ever held back: free and Premium members aren't")
  fun onlySupporters() {
    assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Free, supporterBilledBy("APP_STORE"), serverSupporter("APP_STORE")))
    assertFalse(PremiumUpgrade.isBilledElsewhere(AccessTier.Premium, supporterBilledBy("APP_STORE"), serverSupporter("APP_STORE")))
  }
}
