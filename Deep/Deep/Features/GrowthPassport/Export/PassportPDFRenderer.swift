import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct PassportQRCode: View {
  let text: String

  var body: some View {
    Group {
      if let image = Self.image(for: text) {
        Image(uiImage: image)
          .interpolation(.none)
          .resizable()
          .scaledToFit()
      }
    }
  }

  /// `M` error correction survives a
  /// creased or smudged print.
  static func image(for text: String) -> UIImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage,
          let cg = CIContext().createCGImage(output, from: output.extent)
    else { return nil }
    return UIImage(cgImage: cg)
  }
}

/// `ImageRenderer`'s vector PDF path draws these pages' opacity gradients,
/// masks and images as black or flat discs, so each page is rasterised at 3x
/// (about 216 dpi on A4) and drawn into a Core Graphics PDF instead. The art
/// must already be in `artwork`: a renderer does not wait for images.
enum PassportPDFRenderer {
  enum Failure: Error {
    case cannotCreateFile
    case cannotRenderPage(Int)
  }

  /// Pages are drawn one at a time with a pause between them: `ImageRenderer`
  /// must run on the main actor, and a gap longer than a frame is what lets
  /// the sheet's busy state draw. The pause also ends a cancelled export
  /// between pages.
  @MainActor
  static func render(_ document: PassportDocument, artwork: PassportArtwork, to url: URL) async throws {
    do {
      var box = CGRect(origin: .zero, size: PassportA4.size)
      guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw Failure.cannotCreateFile }
      defer { context.closePDF() }

      for (number, page) in pages(of: document, artwork: artwork).enumerated() {
        try await Task.sleep(for: .milliseconds(20))
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.cgImage else { throw Failure.cannotRenderPage(number + 1) }
        context.beginPDFPage(nil)
        context.draw(image, in: box)
        context.endPDFPage()
      }
    } catch {
      try? FileManager.default.removeItem(at: url)
      throw error
    }
  }

  private static var folder: URL {
    FileManager.default.temporaryDirectory.appending(path: "GrowthPassport", directoryHint: .isDirectory)
  }

  @MainActor
  static func render(_ issue: PassportIssue, artwork: PassportArtwork) async throws -> URL {
    try? FileManager.default.removeItem(at: folder)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: fileName(displayCode: issue.reference.displayCode))
    try await render(PassportDocument(issue: issue), artwork: artwork, to: url)
    return url
  }

  /// The code comes from the server, so only `A-Z`, `0-9` and `-` reach the
  /// file name.
  static func fileName(displayCode: String) -> String {
    let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
    let code = String(displayCode.filter { allowed.contains($0) })
    return code.isEmpty ? "DEEP Growth Passport.pdf" : "DEEP Growth Passport \(code).pdf"
  }

  /// Each page is pinned to the light scheme and the
  /// default type size: paper does not follow the phone's settings.
  @MainActor
  static func pages(of document: PassportDocument, artwork: PassportArtwork) -> [AnyView] {
    let cover = AnyView(PassportDocumentCover(document: document, artwork: artwork).printSettings())
    let portfolio = document.portfolioPages.enumerated().map { offset, blocks in
      AnyView(
        PassportDocumentPortfolio(document: document, blocks: blocks, artwork: artwork, pageNumber: offset + 2)
          .printSettings()
      )
    }
    return [cover] + portfolio
  }
}

private extension View {
  func printSettings() -> some View {
    environment(\.colorScheme, .light)
      .dynamicTypeSize(.large)
  }
}

#Preview("QR") {
  PassportQRCode(text: "https://deeppeace.space/verify/K7M2-Q9XH-4TAB")
    .frame(width: 120, height: 120)
    .padding()
}
