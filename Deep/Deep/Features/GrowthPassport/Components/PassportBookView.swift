import SwiftUI

/// The book is laid out once, with each page at the size it is read at, and
/// placed with one scale and one horizontal offset anchored on the spine. So no
/// text re-wraps while the cover swings, the book lies flat as a two-page
/// spread, or a page is brought close.
///
/// The leaves are a printed object, so they render at one type size, the way a
/// page does: the subtree is pinned to the default Dynamic Type size.
struct PassportBookView: View {
  let passport: GrowthPassport
  let latestIssue: PassportIssueReference?

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var isOpen: Bool
  @State private var paging: PassportPaging
  private let inkedOnArrival: Set<String>
  @AccessibilityFocusState private var focusedPage: Int?
  @State private var tilt: CGSize = .zero
  /// True while a finger is on a page. A drag the system cancels never reaches
  /// `onEnded`, so its release is caught here and the book settles.
  @GestureState private var isDraggingPage = false

  init(passport: GrowthPassport, latestIssue: PassportIssueReference?, openAt rest: PassportPaging.Rest? = nil) {
    self.passport = passport
    self.latestIssue = latestIssue
    let paging = PassportPaging(pageIDs: passport.leaves.map(\.id), openAt: rest)
    _isOpen = State(initialValue: rest != nil)
    _paging = State(initialValue: paging)
    inkedOnArrival = paging.visited
  }

  private var pages: [PassportLeaf] { passport.leaves }
  private var sheetCount: Int { (pages.count + 1) / 2 }

  static let closedWidth: CGFloat = 300
  /// A real passport page is 88 × 125 mm.
  static let aspect: CGFloat = 1.42
  private static let footerHeight: CGFloat = 44
  private static let stackSpacing: CGFloat = 14
  private static let margin: CGFloat = 16

  var body: some View {
    GeometryReader { proxy in
      let page = Self.openSize(in: proxy.size)
      let placement = placement(page: page, width: proxy.size.width)
      VStack(spacing: Self.stackSpacing) {
        book(page: page)
          .transaction(Self.snapPlacement) { book in
            book.modifier(
              PassportPlacement(scale: placement.scale, shift: CGSize(width: placement.spine - proxy.size.width / 2, height: 0))
            )
          }
        // The book is scaled about its centre: the footer moves in by the same
        // amount so it hugs the pages.
        footer
          .transaction(Self.snapPlacement) { footer in
            footer.modifier(
              PassportPlacement(scale: 1, shift: CGSize(width: 0, height: -page.height * (1 - placement.scale) / 2))
            )
          }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: isOpen)
    .sensoryFeedback(.selection, trigger: paging.rest)
    .onChange(of: pages.map(\.id)) { _, ids in
      paging.update(pageIDs: ids)
    }
  }

  /// The size of one page read close.
  static func openSize(in space: CGSize) -> CGSize {
    var width = min(space.width - 2 * margin, 390)
    var height = width * aspect
    let room = space.height - footerHeight - stackSpacing
    if height > room {
      height = room
      width = height / aspect
    }
    return CGSize(width: max(width, 1), height: max(height, 1))
  }

  /// The book's scale, and where its spine sits across the view.
  private func placement(page: CGSize, width: CGFloat) -> (scale: CGFloat, spine: CGFloat) {
    guard isOpen else {
      let scale = min(1, Self.closedWidth / max(page.width, 1))
      return (scale, width / 2 - scale * page.width / 2)
    }
    guard paging.isClose else {
      return (min(1, (width - 2 * Self.margin) / (2 * page.width)), width / 2)
    }
    let spineLeft = (width - page.width) / 2
    let spineRight = (width + page.width) / 2
    return (1, spineLeft + (spineRight - spineLeft) * paging.camera)
  }

  /// Under Reduce Motion a move cross-fades the pages, but the zoom changes
  /// without sweeping across the screen.
  nonisolated private static func snapPlacement(_ transaction: inout Transaction) {
    if transaction.passportPlacementSnaps { transaction.animation = nil }
  }

  // MARK: Book

  /// Two pages wide, with the spine down the middle. The cover and every sheet
  /// are laid out on the right half and swing about the spine.
  private func book(page: CGSize) -> some View {
    ZStack {
      PassportShape.leftPage
        .fill(.passportPageBlock)
        .frame(width: page.width, height: page.height)
        .offset(x: -page.width / 2 - 5, y: 4)
        .shadow(color: Color.lavenderMist.opacity(0.55), radius: 30, x: 0, y: 20)
        .opacity(isOpen ? 1 : 0)
        .accessibilityHidden(true)
      Group {
        PassportShape.page
          .fill(.passportPageBlock)
          .offset(x: 5, y: 4)
          .shadow(color: Color.lavenderMist.opacity(0.55), radius: 30, x: 0, y: 20)
        PassportShape.page
          .fill(.passportPageEdge)
          .offset(x: 2.5, y: 2)
        // The inside of the back cover, which the last page faces when the
        // booklet has an even number of pages.
        PassportCoverLining()
          .clipShape(PassportShape.cover)
      }
      .frame(width: page.width, height: page.height)
      .offset(x: page.width / 2)
      .accessibilityHidden(true)

      PassportCover(
        passport: passport,
        face: .lining,
        angle: isOpen ? -180 : 0,
        tilt: tilt,
        swings: !reduceMotion
      )
      .frame(width: page.width, height: page.height)
      .offset(x: page.width / 2)
      .allowsHitTesting(false)
      .accessibilityHidden(true)

      ZStack {
        ForEach((0..<sheetCount).reversed(), id: \.self) { sheet in
          PassportBookSheet(index: sheet, sheets: paging.sheets, page: page, swings: !reduceMotion) {
            pageFace(2 * sheet, side: .right)
          } back: {
            pageFace(2 * sheet + 1, side: .left)
          }
        }
      }
      .frame(width: 2 * page.width, height: page.height)
      .contentShape(Rectangle())
      .gesture(pageDrag(width: page.width))
      .onChange(of: isDraggingPage) { _, dragging in
        guard !dragging else { return }
        // `onEnded` already settled a normal release; only a cancelled drag
        // is left part way.
        Task { @MainActor in
          if paging.travel != 0 { move(.passportPageTurn) { $0.settle(on: $0.rest) } }
        }
      }
      .onTapGesture { location in
        let side: PassportPageSide = location.x < page.width ? .left : .right
        move(.passportZoom) { $0.toggleZoom(on: side) }
      }
      .allowsHitTesting(isOpen)

      PassportCover(passport: passport, angle: isOpen ? -180 : 0, tilt: tilt, swings: !reduceMotion)
        .frame(width: page.width, height: page.height)
        .contentShape(PassportShape.cover)
        .onTapGesture(perform: open)
        .simultaneousGesture(coverTilt)
        .offset(x: page.width / 2)
        .allowsHitTesting(!isOpen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Growth Passport of \(passport.holder.name)"))
        .accessibilityHint(Text("Opens the passport"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .accessibilityHidden(isOpen)
    }
    .frame(width: 2 * page.width, height: page.height)
    // Leans about the closed cover's centre.
    .rotation3DEffect(.degrees(tilt.width), axis: (x: 0, y: 1, z: 0), anchor: UnitPoint(x: 0.75, y: 0.5), perspective: 0.5)
    .rotation3DEffect(.degrees(-tilt.height), axis: (x: 1, y: 0, z: 0), anchor: UnitPoint(x: 0.75, y: 0.5), perspective: 0.5)
    .dynamicTypeSize(.large)
  }

  /// One printed page, or blank paper past the last page. Its buttons take
  /// touches only while it is held close: lying flat they would be too small
  /// to aim at.
  private func pageFace(_ page: Int, side: PassportPageSide) -> some View {
    PassportLeafSurface(side: side) {
      if pages.indices.contains(page) {
        let leaf = pages[page]
        leafContent(leaf)
          .environment(\.passportStampOrderOffset, stampOrderOffset(for: leaf.id))
          .allowsHitTesting(paging.rest == .close(page: page))
      }
    }
    .accessibilityHidden(!isOpen || !paging.visiblePages.contains(page))
    .accessibilityFocused($focusedPage, equals: page)
    .accessibilityAction(named: Text("Next page")) {
      move(.passportPageTurn) { $0.next() }
    }
    .accessibilityAction(named: Text("Previous page")) {
      move(.passportPageTurn) { $0.previous() }
    }
    .accessibilityAction(named: Text(paging.isClose ? LocalizedStringKey("Lay flat") : "Look closer")) {
      move(.passportZoom) { $0.toggleZoom(on: side) }
    }
  }

  @ViewBuilder
  private func leafContent(_ leaf: PassportLeaf) -> some View {
    let stamped: PassportStamping = if !paging.isVisited(leaf.id) {
      .blank
    } else if reduceMotion || inkedOnArrival.contains(leaf.id) {
      .inked
    } else {
      .pressing
    }
    switch leaf {
    case .identity:
      PassportIdentityLeaf(passport: passport, latestIssue: latestIssue, stamping: stamped)
    case .garden(let plant):
      PassportGardenLeaf(plant: plant, stamping: stamped)
    case .compassion:
      PassportCompassionLeaf(passport: passport, stamping: stamped)
    case .journeys:
      PassportJourneysLeaf(passport: passport, stamping: stamped)
    case .closing:
      PassportClosingLeaf(passport: passport, stamping: stamped)
    }
  }

  /// Two pages seen for the first time together press in reading order, the
  /// right page's stamps after the left page's, so their haptics never land
  /// on top of each other.
  private func stampOrderOffset(for pageID: String) -> Int {
    let arrivals = paging.arrivals
    guard let position = arrivals.firstIndex(of: pageID) else { return 0 }
    return arrivals[..<position].reduce(0) { total, id in
      total + (pages.first { $0.id == id }.map(stampOrders) ?? 0)
    }
  }

  /// One past the highest `order` a leaf's stamps press with; it follows the
  /// orders the leaf views give their `PassportStampPress`es.
  private func stampOrders(_ leaf: PassportLeaf) -> Int {
    switch leaf {
    case .identity: 2
    case .garden(let plant): (plant.stages.filter(\.isReached).map(\.index).max() ?? -1) + 1
    case .compassion: passport.compassion.count
    case .journeys: 3
    case .closing: 1
    }
  }

  // MARK: Chrome

  private var footer: some View {
    ZStack {
      Text("Tap to open")
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
        .opacity(isOpen ? 0 : 1)
        .accessibilityHidden(true)

      HStack(spacing: 14) {
        pageArrow("chevron.left", label: "Previous page", enabled: paging.canGoPrevious) {
          move(.passportPageTurn) { $0.previous() }
        }
        pageNumber
          .font(DeepType.micro.monospacedDigit())
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
          .contentTransition(.numericText())
        pageArrow("chevron.right", label: "Next page", enabled: paging.canGoNext) {
          move(.passportPageTurn) { $0.next() }
        }
      }
      .opacity(isOpen ? 1 : 0)
      .allowsHitTesting(isOpen)
      .accessibilityHidden(!isOpen)
    }
    .frame(height: Self.footerHeight)
    .overlay(alignment: .top) {
      Text("Tap a page to look closer")
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
        .offset(y: Self.footerHeight)
        .opacity(isOpen && !paging.isClose ? 1 : 0)
        .accessibilityHidden(true)
    }
  }

  @ViewBuilder
  private var pageNumber: some View {
    let shown = paging.visiblePages.map { $0 + 1 }
    let count = pages.count
    if shown.count == 2 {
      Text("\(shown[0])–\(shown[1]) OF \(count)")
        .accessibilityLabel(Text("Pages \(shown[0]) and \(shown[1]) of \(count)"))
    } else {
      let page = shown.first ?? 1
      Text("\(page) OF \(count)")
        .accessibilityLabel(Text("Page \(page) of \(count)"))
    }
  }

  private func pageArrow(
    _ symbol: String,
    label: LocalizedStringKey,
    enabled: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(DeepType.caption.weight(.semibold))
        .foregroundStyle(.driftGrey)
        .frame(width: 44, height: Self.footerHeight)
        .contentShape(Rectangle())
    }
    .buttonStyle(.softPress)
    .disabled(!enabled)
    .opacity(enabled ? 1 : 0.3)
    .accessibilityLabel(Text(label))
  }

  // MARK: Gestures

  private var coverTilt: some Gesture {
    DragGesture(minimumDistance: 0)
      .onChanged { value in
        guard !reduceMotion else { return }
        tilt = CGSize(
          width: min(max(value.translation.width / 14, -9), 9),
          height: min(max(value.translation.height / 18, -7), 7)
        )
      }
      .onEnded { value in
        withAnimation(.settle) { tilt = .zero }
        // A touch that barely moved is a tap: open from here too, so opening
        // never loses a race with the lean for the same touch.
        if hypot(value.translation.width, value.translation.height) < 8 { open() }
      }
  }

  /// The drag reads in the book's own points, so one page's width under the
  /// finger is one move whatever the book's scale.
  private func pageDrag(width: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 10)
      .updating($isDraggingPage) { _, state, _ in state = true }
      .onChanged { value in
        paging.scrub(byFraction: Double(value.translation.width / width))
      }
      .onEnded { value in
        let target = paging.releaseTarget(fling: -Double(value.predictedEndTranslation.width / width))
        move(.passportPageTurn) { $0.settle(on: target) }
      }
  }

  // MARK: Motion

  private func open() {
    guard !isOpen else { return }
    withAnimation(reduceMotion ? .passportCrossFade : .passportCoverSwing) {
      isOpen = true
    } completion: {
      settled()
    }
  }

  private func move(_ animation: Animation, _ change: (inout PassportPaging) -> Void) {
    var transaction = Transaction(animation: reduceMotion ? .passportCrossFade : animation)
    transaction.passportPlacementSnaps = reduceMotion
    transaction.addAnimationCompletion { settled() }
    withTransaction(transaction) { change(&paging) }
  }

  private func settled() {
    paging.markSettled()
    focusedPage = paging.visiblePages.first
  }
}

nonisolated private extension Transaction {
  @Entry var passportPlacementSnaps = false
}

/// One scale about the centre and one shift, as a single effect, so Reduce
/// Motion can snap both together: as separate `scaleEffect` and `offset`, the
/// offset still swept across the screen.
private struct PassportPlacement: GeometryEffect {
  var scale: CGFloat
  var shift: CGSize

  var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
    get { AnimatablePair(scale, AnimatablePair(shift.width, shift.height)) }
    set {
      scale = newValue.first
      shift = CGSize(width: newValue.second.first, height: newValue.second.second)
    }
  }

  func effectValue(size: CGSize) -> ProjectionTransform {
    ProjectionTransform(
      CGAffineTransform(translationX: size.width / 2 + shift.width, y: size.height / 2 + shift.height)
        .scaledBy(x: scale, y: scale)
        .translatedBy(x: -size.width / 2, y: -size.height / 2)
    )
  }
}

/// One sheet, printed on both sides. Each side is its own layer: swinging,
/// both share the angle and each shows only while it faces the reader; at
/// rest the front lies on the right of the spine and the back on the left.
private struct PassportBookSheet<Front: View, Back: View>: View, Animatable {
  let index: Int
  var sheets: Double
  let page: CGSize
  let swings: Bool
  @ViewBuilder let front: Front
  @ViewBuilder let back: Back

  var animatableData: Double {
    get { sheets }
    set { sheets = newValue }
  }

  var body: some View {
    let turned = Self.unit(sheets - Double(index))
    let lift = swings ? sin(turned * .pi) : 0
    // Mid-swing the back is drawn mirrored on the front's plane, so it reads
    // the right way round once the sheet is past edge-on. Fully over, it lies
    // flat on the left with no transform, so its buttons hit where they show.
    let backSwings = swings && turned < 1
    let showsBack = swings ? turned >= 0.5 : turned > 0
    ZStack {
      face(.right, lift: lift, dim: index > 0 && swings ? 1 - Self.unit(sheets - Double(index - 1)) : 0) {
        front
      }
      .opacity(swings ? (turned < 0.5 ? 1 : 0) : 1 - turned)
      .rotation3DEffect(.degrees(swings ? -180 * turned : 0), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)

      face(.left, lift: lift, dim: swings ? Self.unit(sheets - Double(index + 1)) : 0) {
        back
      }
      .scaleEffect(x: backSwings ? -1 : 1, y: 1)
      .opacity(swings ? (turned >= 0.5 ? 1 : 0) : turned)
      .rotation3DEffect(.degrees(backSwings ? -180 * turned : 0), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
      .offset(x: backSwings ? 0 : -page.width)
    }
    .frame(width: page.width, height: page.height)
    .offset(x: page.width / 2)
    // Unturned sheets stack with the first on top; turned sheets pile up on
    // the left with the latest on top.
    .zIndex(showsBack ? Double(index + 1) : -Double(index + 1))
  }

  private func face(
    _ side: PassportPageSide,
    lift: Double,
    dim: Double,
    @ViewBuilder content: () -> some View
  ) -> some View {
    content()
      .overlay {
        Color.deepPlum.opacity(dim * 0.16)
          .allowsHitTesting(false)
      }
      .overlay {
        LinearGradient(
          colors: [Color.deepPlum.opacity(0), Color.deepPlum.opacity(0.16 * lift)],
          startPoint: side == .right ? .leading : .trailing,
          endPoint: side == .right ? .trailing : .leading
        )
        .allowsHitTesting(false)
      }
      .clipShape(PassportShape.pageShape(side))
      .shadow(
        color: Color.deepPlum.opacity(0.18 * lift),
        radius: lift > 0.01 ? 16 : 0,
        x: (side == .right ? -6 : 6) * lift,
        y: 4
      )
  }

  private static func unit(_ value: Double) -> Double { min(max(value, 0), 1) }
}

/// The gutter is wider on the spine side, whichever side the page lies on.
struct PassportLeafSurface<Content: View>: View {
  var side: PassportPageSide = .right
  @ViewBuilder let content: Content

  var body: some View {
    content
      .padding(.top, 26)
      .padding(.leading, side == .right ? 30 : 22)
      .padding(.trailing, side == .right ? 22 : 30)
      .padding(.bottom, 22)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .background { PassportPaper(side: side) }
  }
}

#if DEBUG
struct PassportLeafPreview<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    PassportLeafSurface { content }
      .clipShape(PassportShape.page)
      .frame(width: 358, height: 508)
      .dynamicTypeSize(.large)
      .padding()
      .background { AtmosphereBackground() }
  }
}

#Preview("Book, closed") {
  PassportBookView(passport: .sixMonths, latestIssue: nil)
    .background { AtmosphereBackground() }
}

#Preview("Book, flat on the garden") {
  PassportBookView(passport: .twoYears, latestIssue: .sample, openAt: .flat(spread: 1))
    .background { AtmosphereBackground() }
}

#Preview("Book, flat on the endpaper") {
  PassportBookView(passport: .unplanted, latestIssue: .sample, openAt: .flat(spread: 2))
    .background { AtmosphereBackground() }
}

#Preview("Book, a left page held close") {
  PassportBookView(passport: .twoYears, latestIssue: .sample, openAt: .close(page: 1))
    .background { AtmosphereBackground() }
}
#endif
