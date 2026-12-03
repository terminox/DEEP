import SwiftUI
import UIKit

struct PassportDocument: Equatable {
  let passport: GrowthPassport
  let issue: PassportIssueReference?

  init(issue: PassportIssue) {
    self.passport = issue.passport
    self.issue = issue.reference
  }

  init(previewing passport: GrowthPassport, holderName: String) {
    self.passport = GrowthPassport(
      language: passport.language,
      timeZone: passport.timeZone,
      holder: PassportHolder(name: holderName, memberSince: passport.holder.memberSince),
      plants: passport.plants,
      practice: passport.practice,
      pause: passport.pause,
      compassion: passport.compassion,
      peaceMessages: passport.peaceMessages
    )
    self.issue = nil
  }

  /// Printed in the language the record was frozen in, so the names the server
  /// translated and the words around them always match.
  var locale: Locale { passport.language.locale }

  var portfolioPages: [[PassportDocumentBlock]] {
    PassportDocumentBlock.paginate(passport, capacity: PassportA4.contentHeight)
  }

  var pageCount: Int { 1 + portfolioPages.count }
}

enum PassportA4 {
  static let size = CGSize(width: 595, height: 842)
  static let horizontalMargin: CGFloat = 44
  static let verticalMargin: CGFloat = 32
  static let headerHeight: CGFloat = 40
  static let footerHeight: CGFloat = 72
  static let sectionSpacing: CGFloat = 16

  static var contentHeight: CGFloat {
    size.height - verticalMargin * 2 - headerHeight - footerHeight - sectionSpacing * 2
  }

  static var contentWidth: CGFloat { size.width - horizontalMargin * 2 }
}

/// One section of the portfolio. Every block draws at a height fixed here, so
/// pages are planned before anything is drawn, and nothing is ever clipped: a
/// block that does not fit starts a new page.
enum PassportDocumentBlock: Hashable {
  case garden([PassportPlant])
  case practice
  case compassion
  case journeys

  static let eyebrowHeight: CGFloat = 22
  static let plantRowHeight: CGFloat = 112
  static let plantRowSpacing: CGFloat = 8
  static let practiceHeight: CGFloat = 60
  static let causeRowHeight: CGFloat = 18
  static let ringDiameter: CGFloat = 88
  static let journeysHeight: CGFloat = 58

  func height(in passport: GrowthPassport) -> CGFloat {
    switch self {
    case .garden(let plants):
      let rows = CGFloat(plants.count)
      return Self.eyebrowHeight + rows * Self.plantRowHeight + max(rows - 1, 0) * Self.plantRowSpacing
    case .practice:
      return Self.eyebrowHeight + Self.practiceHeight
    case .compassion:
      return Self.eyebrowHeight + Self.compassionPanelHeight(causes: passport.compassion.count)
    case .journeys:
      return Self.eyebrowHeight + Self.journeysHeight
    }
  }

  static func compassionPanelHeight(causes: Int) -> CGFloat {
    max(ringDiameter, CGFloat(causes) * causeRowHeight) + 28
  }

  static func paginate(_ passport: GrowthPassport, capacity: CGFloat) -> [[PassportDocumentBlock]] {
    var pages: [[PassportDocumentBlock]] = []
    var page: [PassportDocumentBlock] = []
    var used: CGFloat = 0

    func spacing() -> CGFloat { page.isEmpty ? 0 : PassportA4.sectionSpacing }

    func startPage() {
      if !page.isEmpty { pages.append(page) }
      page = []
      used = 0
    }

    func place(_ block: PassportDocumentBlock) {
      let height = block.height(in: passport)
      if used + spacing() + height > capacity, !page.isEmpty { startPage() }
      used += spacing() + height
      page.append(block)
    }

    var plants = passport.plants[...]
    while !plants.isEmpty {
      let room = capacity - used - spacing() - eyebrowHeight
      let fits = max(1, Int((room + plantRowSpacing) / (plantRowHeight + plantRowSpacing)))
      if room < plantRowHeight, !page.isEmpty {
        startPage()
        continue
      }
      let chunk = Array(plants.prefix(fits))
      plants = plants.dropFirst(chunk.count)
      place(.garden(chunk))
    }

    let practice = passport.practice
    if practice.sessions > 0 || practice.minutes > 0 || practice.practiceDays > 0 { place(.practice) }
    if !passport.compassion.isEmpty { place(.compassion) }
    if practice.firstSessionOn != nil || passport.pause.attended > 0 || passport.peaceMessages.count > 0 {
      place(.journeys)
    }
    pages.append(page)
    return pages
  }
}

/// Stage art already in memory, so a page renders in one pass: `ImageRenderer`
/// does not wait for an image to arrive.
struct PassportArtwork {
  private var images: [URL: UIImage] = [:]

  static let empty = PassportArtwork()

  func image(for url: URL?) -> UIImage? {
    url.flatMap { images[$0] }
  }

  static func load(for passport: GrowthPassport, using loader: any ImageLoading) async -> PassportArtwork {
    var artwork = PassportArtwork()
    let urls = Set(passport.plants.flatMap { $0.stages.compactMap(\.artURL) })
    for url in urls {
      if let image = try? await loader.image(for: url) {
        artwork.images[url] = image
      }
    }
    return artwork
  }
}
