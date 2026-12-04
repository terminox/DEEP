import SwiftUI

/// The leaf screen, so it owns the atmosphere; `GrowthPassportCoordinatorView` above it carries no styling.
struct GrowthPassportView: View {
  @Environment(\.passportStore) private var store
  @Environment(\.premiumAccess) private var premiumAccess
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openPaywall) private var openPaywall

  var body: some View {
    ZStack {
      AtmosphereBackground()

      content
        .padding(.top, 56)
        .padding(.bottom, 12)
        .animation(.bloom, value: store.state)
    }
    .overlay(alignment: .topTrailing) {
      HeaderIconButton(
        systemName: "xmark",
        accessibilityLabel: String(localized: "Close", bundle: .localized(for: locale), locale: locale)
      ) {
        dismiss()
      }
      .padding(.horizontal, .edge)
      .padding(.top, 8)
    }
    // Opening re-reads the record; so does any change in the premium answer,
    // which is what the server's `premium_locked` follows.
    .task(id: premiumAccess.contentEpoch) { await store.load() }
  }

  @ViewBuilder
  private var content: some View {
    switch store.state {
    case .loading:
      PassportBookSkeleton()
        .transition(.opacity)
    case .loaded(let snapshot):
      PassportBookView(passport: snapshot.passport, latestIssue: snapshot.latestIssue)
        .transition(.opacity)
    case .failed(.unavailable):
      failure
        .transition(.opacity)
    case .failed(.premiumLocked):
      locked
        .transition(.opacity)
    }
  }

  private var failure: some View {
    VStack(spacing: 14) {
      Text("We couldn't open your Growth Passport just now.")
        .font(DeepType.body)
        .foregroundStyle(.driftGrey)
        .multilineTextAlignment(.center)
      chip("Try again") {
        Task { await store.load() }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(.horizontal, .edge)
  }

  private var locked: some View {
    VStack(spacing: 14) {
      Text("Your Growth Passport is part of DEEP Premium.")
        .font(DeepType.body)
        .foregroundStyle(.driftGrey)
        .multilineTextAlignment(.center)
      chip("See DEEP Premium") {
        openPaywall(.growthPassport)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(.horizontal, .edge)
  }

  private func chip(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(DeepType.body.weight(.medium))
        .foregroundStyle(.deepPlum)
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .frostedCard(cornerRadius: .chip)
    }
    .buttonStyle(.softPress)
  }
}

struct PassportBookSkeleton: View {
  var body: some View {
    GeometryReader { proxy in
      let open = PassportBookView.openSize(in: proxy.size)
      let width = min(PassportBookView.closedWidth, open.width)
      VStack(spacing: 0) {
        SkeletonTextLine(width: 70)
          .padding(.top, 62)
        SkeletonTextLine(width: 120)
          .padding(.top, 14)
        Spacer(minLength: 0)
        SkeletonBlock(cornerRadius: .chip)
          .frame(width: 150, height: 150)
        SkeletonTextLine(width: 110)
          .padding(.top, 18)
        Spacer(minLength: 0)
        SkeletonTextLine(width: 130)
          .padding(.bottom, 48)
      }
      .frame(width: width, height: width * PassportBookView.aspect)
      .background(PassportShape.cover.fill(Color.passportLeather.opacity(0.35)))
      .frame(width: proxy.size.width, height: open.height, alignment: .center)
      .skeletonBreath()
    }
  }
}

#if DEBUG
#Preview("Passport, loaded") {
  GrowthPassportView()
    .environment(\.passportStore, .loaded(.sixMonths, latestIssue: .sample))
}

#Preview("Passport, loading") {
  GrowthPassportView()
    .environment(\.passportStore, .loading)
}

#Preview("Passport, failed") {
  GrowthPassportView()
    .environment(\.passportStore, .failed(.unavailable))
}

#Preview("Passport, locked") {
  GrowthPassportView()
    .environment(\.passportStore, .failed(.premiumLocked))
}
#endif
