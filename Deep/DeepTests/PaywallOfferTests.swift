import Testing
import Foundation
@testable import Deep

/// Which plans the paywall offers: the ones that open what the door asked
/// for, a step up from what the member already has, in the canonical order.
@MainActor
struct PaywallOfferTests {
  private static let plans = MockSubscriptionStore.samplePlans

  private static func ids(required: AccessTier, member: AccessTier) -> [String] {
    PaywallOffer.plans(plans, required: required, member: member).map(\.id)
  }

  @Test("A free member at a Supporter door sees all three plans, DEEP Premium first")
  func freeAtSupporterDoor() {
    #expect(Self.ids(required: .supporter, member: .free)
      == [DeepProduct.yearly, DeepProduct.monthly, DeepProduct.supporterMonthly])
  }

  @Test("Any DEEP Premium door offers DEEP Premium only")
  func premiumDoor() {
    #expect(Self.ids(required: .premium, member: .free) == [DeepProduct.yearly, DeepProduct.monthly])
    #expect(Self.ids(required: .premium, member: .supporter) == [DeepProduct.yearly, DeepProduct.monthly])
  }

  @Test("A DEEP Supporter member is offered DEEP Premium only, from any door")
  func supporterMember() {
    for required in AccessTier.allCases {
      #expect(Self.ids(required: required, member: .supporter) == [DeepProduct.yearly, DeepProduct.monthly])
    }
  }

  @Test("A DEEP Premium member is offered nothing")
  func premiumMember() {
    for required in AccessTier.allCases {
      #expect(Self.ids(required: required, member: .premium).isEmpty)
      #expect(PaywallOffer.expectedRowCount(required: required, member: .premium) == 0)
    }
  }

  @Test("The skeleton holds as many rows as will land")
  func skeletonRows() {
    #expect(PaywallOffer.expectedRowCount(required: .supporter, member: .free) == 3)
    #expect(PaywallOffer.expectedRowCount(required: .premium, member: .free) == 2)
    #expect(PaywallOffer.expectedRowCount(required: .supporter, member: .supporter) == 2)
    for required in AccessTier.allCases {
      for member in AccessTier.allCases {
        #expect(
          PaywallOffer.expectedRowCount(required: required, member: member)
            == PaywallOffer.plans(Self.plans, required: required, member: member).count
        )
      }
    }
  }

  @Test("Each door asks for the right membership")
  func doorTiers() {
    #expect(PaywallSource.settings.requiredTier == .supporter)
    #expect(PaywallSource.onboarding.requiredTier == .supporter)
    #expect(PaywallSource.growthPassport.requiredTier == .premium)
    #expect(PaywallSource.lockedSound(.supporter).requiredTier == .supporter)
    #expect(PaywallSource.lockedSound(.premium).requiredTier == .premium)
    #expect(PaywallSource.lockedPlant(.premium).requiredTier == .premium)
    // A door can never ask for less than a membership.
    #expect(PaywallSource.lockedSound(.free).requiredTier == .supporter)
  }

  @Test("Doors that differ only by tier are different routes")
  func doorIdentity() {
    #expect(PaywallSource.lockedSound(.supporter) != PaywallSource.lockedSound(.premium))
    #expect(PaywallSource.lockedSound(.supporter).id != PaywallSource.lockedPlant(.supporter).id)
  }

  @Test("The -DeepMockSubscriptions launch argument picks the member")
  func mockLaunchVariants() {
    #expect(MockSubscriptionStore.launchVariant(arguments: ["Deep", "-DeepMockSubscriptions"]).status == .none)
    #expect(MockSubscriptionStore.launchVariant(arguments: ["Deep", "-DeepMockSubscriptions", "supporter"]).status
      == .subscribed(productID: DeepProduct.supporterMonthly, tier: .supporter))
    #expect(MockSubscriptionStore.launchVariant(arguments: ["Deep", "-DeepMockSubscriptions", "premium"]).status
      == .subscribed(productID: DeepProduct.yearly, tier: .premium))
    #expect(MockSubscriptionStore.launchVariant(arguments: ["Deep", "-DeepMockSubscriptions", "-Other"]).status == .none)
  }

  @Test("A member whose tier opens the door's item is acknowledged, not sold to")
  func alreadyOpenAtItemDoors() {
    // A DEEP Supporter member at a Supporter-locked sound or plant.
    #expect(PaywallOffer.isAlreadyOpen(required: .supporter, member: .supporter, namesAnItem: true))
    // …but not at a DEEP Premium one, nor at the Growth Passport.
    #expect(!PaywallOffer.isAlreadyOpen(required: .premium, member: .supporter, namesAnItem: true))
    #expect(!PaywallOffer.isAlreadyOpen(required: PaywallSource.growthPassport.requiredTier, member: .supporter, namesAnItem: true))
    #expect(!PaywallOffer.isAlreadyOpen(required: .supporter, member: .free, namesAnItem: true))
  }

  @Test("At a general door only DEEP Premium is acknowledged; DEEP Supporter is offered the step up")
  func alreadyOpenAtGeneralDoors() {
    for source in [PaywallSource.settings, .onboarding] {
      #expect(!source.namesAnItem)
      #expect(!PaywallOffer.isAlreadyOpen(required: source.requiredTier, member: .supporter, namesAnItem: false))
      #expect(PaywallOffer.isAlreadyOpen(required: source.requiredTier, member: .premium, namesAnItem: false))
      #expect(!PaywallOffer.isAlreadyOpen(required: source.requiredTier, member: .free, namesAnItem: false))
    }
    #expect(PaywallSource.lockedSound(.supporter).namesAnItem)
    #expect(PaywallSource.lockedPlant(.premium).namesAnItem)
    #expect(PaywallSource.growthPassport.namesAnItem)
  }

  // MARK: - Upgrading in another store

  @Test("A DEEP Supporter billed by Google Play is told to upgrade there; one billed here is sold to")
  func upgradeElsewhereFromTheStore() {
    let supporter = SubscriptionState.subscribed(productID: "deep.supporter.monthly:monthly", tier: .supporter)
    #expect(PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: supporter, storeBilling: .elsewhere, server: nil))
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: supporter, storeBilling: .appStore, server: nil))
    // Promotional: no store bills it, so buying here replaces nothing.
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: supporter, storeBilling: .granted, server: nil))
    // Free and DEEP Premium members are never blocked by it.
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .free, storeState: .none, storeBilling: .elsewhere, server: nil))
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .premium, storeState: supporter, storeBilling: .elsewhere, server: nil))
  }

  @Test("When only the server sees DEEP Supporter, its store field decides")
  func upgradeElsewhereFromTheServer() {
    func server(_ store: String?) -> ServerEntitlement {
      ServerEntitlement(isActive: false, tier: .supporter, productID: DeepProduct.supporterMonthly, store: store)
    }
    #expect(PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: .none, storeBilling: .appStore, server: server("PLAY_STORE")))
    #expect(PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: .none, storeBilling: .appStore, server: server("STRIPE")))
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: .none, storeBilling: .appStore, server: server("APP_STORE")))
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: .none, storeBilling: .appStore, server: server("PROMOTIONAL")))
    // No store at all is a server-side grant.
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: .none, storeBilling: .appStore, server: server(nil)))
    // Nobody named the subscription (a grace window): nothing to block on.
    #expect(!PaywallOffer.upgradeIsElsewhere(member: .supporter, storeState: .none, storeBilling: .appStore, server: nil))
  }

  @Test("The server's store names map onto who bills")
  func serverStoreNames() {
    #expect(MembershipBilling(serverStore: "APP_STORE") == .appStore)
    #expect(MembershipBilling(serverStore: "MAC_APP_STORE") == .appStore)
    #expect(MembershipBilling(serverStore: "TEST_STORE") == .appStore)
    #expect(MembershipBilling(serverStore: "PROMOTIONAL") == .granted)
    #expect(MembershipBilling(serverStore: nil) == .granted)
    #expect(MembershipBilling(serverStore: "PLAY_STORE") == .elsewhere)
    #expect(MembershipBilling(serverStore: "AMAZON") == .elsewhere)
  }

  @Test("The supporter-play launch variant is a DEEP Supporter billed elsewhere")
  func supporterOnPlayVariant() {
    let store = MockSubscriptionStore.launchVariant(arguments: ["Deep", "-DeepMockSubscriptions", "supporter-play"])
    #expect(store.status.tier == .supporter)
    #expect(store.billing == .elsewhere)
  }
}
