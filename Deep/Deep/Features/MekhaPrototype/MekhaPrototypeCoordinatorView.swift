#if DEBUG
import SwiftUI

// PROTOTYPE, throwaway. The no-login harness: the real screens on fixtures.

struct MekhaPrototypeCoordinatorView: View {
  @State private var path = NavigationPath()
  @State private var fixtures = MekhaFixtures(day: MekhaPrototype.shared.dials.day)
  private let prototype = MekhaPrototype.shared

  var body: some View {
    ZStack {
      Color.moonCream.ignoresSafeArea()
      switch prototype.dials.screen {
      case .home:
        NavigationStack(path: $path) {
          GlobalPauseHomeView()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: DeepSession.self) { DeepSessionIntroView(session: $0) }
        }
        .environment(\.openDeepSession) { path.append($0) }
      case .garden:
        MindGardenCoordinatorView()
      case .compassion:
        CompassionPortfolioCoordinatorView()
      }
    }
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.practiceStore, fixtures.practice)
    .environment(\.gardenStore, fixtures.garden)
    .environment(\.heartLedger, fixtures.ledger)
    .environment(\.premiumAccess, fixtures.premium)
    .environment(\.passportStore, fixtures.passport)
    .environment(\.locale, .app)
    .preferredColorScheme(.light)
    .onChange(of: prototype.dials.day) { _, day in fixtures = MekhaFixtures(day: day) }
  }
}

private struct MekhaFixtures {
  let practice: MockPracticeStore
  let garden: GardenStore
  let ledger: HeartLedger
  let premium: PremiumAccess
  let passport = PassportStore(remote: MockPassportRemote(passport: .twoYears))

  init(day: MekhaDay) {
    switch day {
    case .firstDay:
      practice = .fresh
      garden = .fresh
      ledger = HeartLedger(balance: 0)
      premium = .free
    case .inProgress:
      practice = MockPracticeStore()
      garden = .sample
      ledger = .sample
      premium = .member
    case .fullDay:
      practice = MockPracticeStore(minutesToday: 10)
      garden = .flourishing
      ledger = HeartLedger(balance: 2_468, heartsGiven: 318, heartsEarnedToday: HeartLedger.dailyEarnCeiling)
      premium = .member
    }
  }
}

#Preview("Mekha prototype") {
  MekhaPrototypeCoordinatorView()
}
#endif
