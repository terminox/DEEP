import SwiftUI
import UIKit

struct PassportExportSheet: View {
  let snapshot: PassportSnapshot

  @Environment(\.passportStore) private var store
  @Environment(\.imageLoader) private var imageLoader
  @Environment(\.locale) private var locale
  @Environment(\.openPaywall) private var openPaywall

  @State private var name: String
  /// The name being exported. The export runs as this task's work, so closing
  /// the sheet cancels it; a second tap while one is running does nothing.
  @State private var exportingName: String?
  @State private var flow: PassportExportFlow?
  @State private var artwork = PassportArtwork.empty
  @State private var sharing: PassportExportFile?
  @FocusState private var isEditingName: Bool

  init(snapshot: PassportSnapshot) {
    self.snapshot = snapshot
    _name = State(initialValue: snapshot.passport.holder.name)
  }

  private var state: PassportExportState { flow?.state ?? .editing }
  private var canExport: Bool { PassportExportFlow.isValidName(name) && state != .issuing }

  private var preview: PassportDocument {
    PassportDocument(previewing: snapshot.passport, holderName: PassportExportFlow.printedName(name))
  }

  var body: some View {
    VStack(spacing: 18) {
      VStack(spacing: 6) {
        Text("YOUR GROWTH PASSPORT")
          .font(DeepType.micro)
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
        Text("Ready to print or share")
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
          .multilineTextAlignment(.center)
      }
      .padding(.top, 28)
      .padding(.horizontal, .edge)

      nameField
        .padding(.horizontal, .edge)

      PassportDocumentPreview(document: preview, artwork: artwork)

      VStack(spacing: 10) {
        RewardContinueButton(
          "Export PDF",
          isBusy: state == .issuing,
          accessibilityHint: "Issues your passport and opens the share sheet"
        ) {
          isEditingName = false
          if exportingName == nil, state != .issuing { exportingName = name }
        }
        .disabled(!canExport)
        .opacity(PassportExportFlow.isValidName(name) ? 1 : 0.5)

        if case .failed(let failure) = state {
          Text(message(for: failure))
            .font(DeepType.caption)
            .foregroundStyle(.driftGrey)
            .multilineTextAlignment(.center)
            .transition(.opacity)
        }
      }
      .padding(.horizontal, .edge)
      .padding(.bottom, 12)
      .animation(.bloom, value: state)
    }
    .background { AtmosphereBackground() }
    .presentationDragIndicator(.visible)
    .task {
      if flow == nil {
        let store = store
        let loader = imageLoader
        flow = PassportExportFlow(
          issue: { name throws(PassportRemoteError) in try await store.issue(holderName: name) },
          render: { issue in
            let artwork = await PassportArtwork.load(for: issue.passport, using: loader)
            return try await PassportPDFRenderer.render(issue, artwork: artwork)
          }
        )
      }
      artwork = await PassportArtwork.load(for: snapshot.passport, using: imageLoader)
    }
    .task(id: exportingName) {
      guard let exportingName else { return }
      await flow?.export(holderName: exportingName)
      self.exportingName = nil
    }
    .onChange(of: state) { _, state in
      switch state {
      case .ready(let file): sharing = file
      case .failed(.premiumLocked): openPaywall(.growthPassport)
      default: break
      }
    }
    .onChange(of: name) {
      if case .failed = state { flow?.edit() }
    }
    .sheet(item: $sharing, onDismiss: { flow?.edit() }) { file in
      PassportShareSheet(url: file.url)
        .presentationDetents([.medium, .large])
        .ignoresSafeArea()
    }
  }

  /// The name printed on the passport. An application wants the applicant's
  /// full name, so the field says so and starts from the display name.
  private var nameField: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("NAME ON THE PASSPORT")
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.driftGrey)
      TextField("Your full name", text: $name)
        .font(DeepType.sectionTitle)
        .foregroundStyle(.deepPlum)
        .textContentType(.name)
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled()
        .submitLabel(.done)
        .focused($isEditingName)
        .onChange(of: name) { _, typed in
          if typed.count > PassportExportFlow.nameLimit {
            name = String(typed.prefix(PassportExportFlow.nameLimit))
          }
        }
      Text("Use your full name, as it appears on your applications.")
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .frostedCard(cornerRadius: .tile)
  }

  private func message(for failure: PassportExportFailure) -> LocalizedStringKey {
    switch failure {
    case .premiumLocked: "Exporting your passport is part of DEEP Premium."
    case .rateLimited: "You've exported many times today. Try again tomorrow."
    case .unavailable: "We couldn't reach DEEP just now. Try again in a moment."
    case .rendering: "The PDF couldn't be made just now. Try again."
    }
  }
}

struct PassportDocumentPreview: View {
  let document: PassportDocument
  let artwork: PassportArtwork

  var body: some View {
    GeometryReader { proxy in
      let scale = min(proxy.size.width / PassportA4.size.width, proxy.size.height / PassportA4.size.height) * 0.9
      let pages = PassportPDFRenderer.pages(of: document, artwork: artwork)
      ScrollView(.horizontal) {
        LazyHStack(spacing: 0) {
          ForEach(pages.indices, id: \.self) { index in
            pages[index]
              .scaleEffect(scale)
              .frame(width: PassportA4.size.width * scale, height: PassportA4.size.height * scale)
              .clipShape(RoundedRectangle(cornerRadius: .passportPrintSheet, style: .continuous))
              .shadow(color: Color.lavenderMist.opacity(0.35), radius: 18, y: 10)
              .frame(width: proxy.size.width, height: proxy.size.height)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(Text("Page \(index + 1) of \(pages.count)"))
          }
        }
        .scrollTargetLayout()
      }
      .scrollTargetBehavior(.paging)
      .scrollIndicators(.hidden)
    }
  }
}

struct PassportShareSheet: UIViewControllerRepresentable {
  let url: URL

  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [url], applicationActivities: nil)
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

#if DEBUG
#Preview("Export sheet") {
  PassportExportSheet(snapshot: PassportSnapshot(passport: .sixMonths, latestIssue: nil))
    .environment(\.passportStore, .loaded(.sixMonths))
}

#Preview("Share sheet") {
  PassportShareSheet(url: URL(fileURLWithPath: "/tmp/passport.pdf"))
}
#endif
