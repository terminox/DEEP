import Testing
import SwiftUI
import UIKit
import PDFKit
@testable import Deep

/// It writes files, so it only runs when asked for by name, with a folder:
///
///     TEST_RUNNER_PASSPORT_RENDER_DIR=/some/folder xcodebuild test … \
///       -only-testing:DeepTests/GrowthPassportRenderTests
///
/// `TEST_RUNNER_PASSPORT_ART_DIR` may name a folder holding the seeded
/// `oak-seedling.png`, `oak-young.png` and `oak-mature.png`, so the oak's
/// stages render with their real art; anything else renders as gradients.
///
/// Each leaf renders through `openAt`, which opens the book with that leaf's
/// stamps already down: pressed in, they would ink a beat after the leaf
/// appears, and a single-frame renderer would catch them blank.
@MainActor
struct GrowthPassportRenderTests {
  private static let folder = ProcessInfo.processInfo.environment["PASSPORT_RENDER_DIR"]
  private static let screen = CGSize(width: 402, height: 780)

  @Test(.enabled(if: folder != nil))
  func rendersBooklet() throws {
    let english = Locale(identifier: "en-US")
    let thai = Locale(identifier: "th")
    let fixtures: [(String, GrowthPassport, Locale)] = [
      ("firstweek", .firstWeek, english),
      ("sixmonths", .sixMonths, english),
      ("twoyears", .twoYears, english),
      ("newcomer", .newcomer, english),
      ("thai", .sixMonthsThai, thai),
    ]
    for (name, passport, locale) in fixtures {
      try write(book(passport, leaf: nil, locale: locale), to: "\(name)-0-closed")
      for (offset, leaf) in passport.leaves.enumerated() {
        try write(book(passport, leaf: offset, locale: locale), to: "\(name)-\(offset + 1)-\(leaf.id)")
      }
    }
    try write(book(.unplanted, leaf: 0, locale: english), to: "unplanted-1-identity")
    try write(
      ZStack {
        AtmosphereBackground(animated: false)
        PassportBookSkeleton()
      },
      to: "state-loading"
    )
    try write(
      ZStack {
        AtmosphereBackground(animated: false)
        VStack(spacing: 16) {
          GrowthPassportCard()
          GrowthPassportCard(isLocked: true)
        }
        .padding(.edge)
      }
      .environment(\.locale, english),
      to: "card"
    )
  }

  @Test(.enabled(if: folder != nil))
  func rendersPDF() async throws {
    let folder = try #require(Self.folder)
    for (name, passport) in [("sixmonths", GrowthPassport.sixMonths), ("crowded", .crowded), ("thai", .sixMonthsThai)] {
      let issue = PassportIssue.sample(passport)
      let artwork = await PassportArtwork.load(for: passport, using: Self.loader)
      let url = try await PassportPDFRenderer.render(issue, artwork: artwork)
      let kept = URL(fileURLWithPath: folder).appending(path: "passport-\(name).pdf")
      try? FileManager.default.removeItem(at: kept)
      try FileManager.default.copyItem(at: url, to: kept)

      // Read back from the file on disk, never from the views that made it.
      let document = try #require(PDFDocument(url: kept))
      for index in 0..<document.pageCount {
        let page = try #require(document.page(at: index))
        let image = page.thumbnail(of: CGSize(width: 1190, height: 1684), for: .mediaBox)
        try #require(image.pngData()).write(to: URL(fileURLWithPath: folder).appending(path: "pdf-\(name)-page\(index + 1).png"))
      }
      print("wrote \(kept.path), \(document.pageCount) pages")
    }
  }

  // MARK: - Helpers

  private func book(_ passport: GrowthPassport, leaf: Int?, locale: Locale) -> some View {
    ZStack {
      AtmosphereBackground(animated: false)
      PassportBookView(passport: passport, latestIssue: leaf == nil ? nil : .sample, openAt: leaf)
        .padding(.top, 56)
        .padding(.bottom, 12)
    }
    .environment(\.locale, locale)
  }

  private func write(_ content: some View, to name: String) throws {
    let folder = try #require(Self.folder)
    let renderer = ImageRenderer(
      content: content
        .frame(width: Self.screen.width, height: Self.screen.height)
        .environment(\.imageLoader, Self.loader)
    )
    renderer.scale = 2
    let image = try #require(renderer.uiImage, "no image for \(name)")
    try #require(image.pngData()).write(to: URL(fileURLWithPath: folder).appending(path: "\(name).png"))
  }

  private static let loader = SeededArtLoader()
}

private final class SeededArtLoader: ImageLoading {
  private let fallback = FixtureImageLoader()
  private let folder = ProcessInfo.processInfo.environment["PASSPORT_ART_DIR"]
  private let files = ["oak-0": "oak-seedling.png", "oak-1": "oak-young.png", "oak-2": "oak-mature.png"]

  func cachedImage(for url: URL) -> UIImage? {
    seeded(url) ?? fallback.cachedImage(for: url)
  }

  func image(for url: URL) async throws -> UIImage {
    if let image = seeded(url) { return image }
    return try await fallback.image(for: url)
  }

  private func seeded(_ url: URL) -> UIImage? {
    guard let folder, let file = files[url.deletingPathExtension().lastPathComponent] else { return nil }
    return UIImage(contentsOfFile: "\(folder)/\(file)")
  }
}
