import SwiftUI

/// The book is laid out once at its open size and scaled down while closed,
/// so no text re-wraps while the cover swings and the book grows.
///
/// The leaves are a printed object, so they render at one type size, the way a
/// page does: the subtree is pinned to the default Dynamic Type size.
struct PassportBookView: View {
  let passport: GrowthPassport
  let latestIssue: PassportIssueReference?

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.locale) private var locale

  @State private var isOpen: Bool
  @State private var paging: PassportPaging
  private let inkedOnArrival: Set<String>
  @AccessibilityFocusState private var focusedLeaf: String?
  @State private var tilt: CGSize = .zero
  /// True while a finger is on a leaf. A drag the system cancels never reaches
  /// `onEnded`, so its release is caught here and the leaf settles.
  @GestureState private var isDraggingPage = false

  init(passport: GrowthPassport, latestIssue: PassportIssueReference?, openAt leaf: Int? = nil) {
    self.passport = passport
    self.latestIssue = latestIssue
    let paging = PassportPaging(leafIDs: passport.leaves.map(\.id), openAt: leaf)
    _isOpen = State(initialValue: leaf != nil)
    _paging = State(initialValue: paging)
    inkedOnArrival = paging.visited
  }

  private var leaves: [PassportLeaf] { passport.leaves }
  private var index: Int { paging.index }
  private var lastIndex: Int { paging.lastIndex }

  static let closedWidth: CGFloat = 300
  /// A real passport page is 88 × 125 mm.
  static let aspect: CGFloat = 1.42
  private static let footerHeight: CGFloat = 44
  private static let stackSpacing: CGFloat = 14

  var body: some View {
    GeometryReader { proxy in
      let open = Self.openSize(in: proxy.size)
      let closedScale = min(1, Self.closedWidth / max(open.width, 1))
      // While closed the book is scaled about its centre: the footer moves
      // in by the same amount so it hugs the cover.
      let inset = open.height * (1 - closedScale) / 2
      VStack(spacing: Self.stackSpacing) {
        book(size: open)
          .scaleEffect(isOpen ? 1 : closedScale)
        footer
          .offset(y: isOpen ? 0 : -inset)
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: isOpen)
    .sensoryFeedback(.selection, trigger: index)
    .onChange(of: leaves.map(\.id)) { _, ids in
      paging.update(leafIDs: ids)
    }
  }

  static func openSize(in space: CGSize) -> CGSize {
    var width = min(space.width - 32, 390)
    var height = width * aspect
    let room = space.height - footerHeight - stackSpacing
    if height > room {
      height = room
      width = height / aspect
    }
    return CGSize(width: max(width, 1), height: max(height, 1))
  }

  // MARK: Book

  private func book(size: CGSize) -> some View {
    ZStack {
      PassportShape.page
        .fill(.passportPageBlock)
        .offset(x: 5, y: 4)
        .shadow(color: Color.lavenderMist.opacity(0.55), radius: 30, x: 0, y: 20)
        .accessibilityHidden(true)
      PassportShape.page
        .fill(.passportPageEdge)
        .offset(x: 2.5, y: 2)
        .accessibilityHidden(true)

      PassportCover(
        passport: passport,
        face: .lining,
        angle: isOpen ? -180 : 0,
        tilt: tilt,
        swings: !reduceMotion
      )
      .allowsHitTesting(false)
      .accessibilityHidden(true)

      ZStack {
        // Lower leaves first so leaf 0 sits on top.
        ForEach(Array(leaves.enumerated()).reversed(), id: \.element.id) { offset, leaf in
          PassportBookLeaf(index: offset, position: paging.position, swings: !reduceMotion) {
            leafContent(leaf)
          }
          .allowsHitTesting(offset == index)
          .accessibilityHidden(!isOpen || offset != index)
          .accessibilityFocused($focusedLeaf, equals: leaf.id)
          .accessibilityAction(named: Text("Next page")) {
            if index < lastIndex { turn(to: index + 1) }
          }
          .accessibilityAction(named: Text("Previous page")) {
            if index > 0 { turn(to: index - 1) }
          }
        }
      }
      .contentShape(Rectangle())
      .gesture(pageDrag(width: size.width))
      .onChange(of: isDraggingPage) { _, dragging in
        guard !dragging else { return }
        // `onEnded` already settled a normal release; only a cancelled drag
        // is left mid-turn.
        Task { @MainActor in
          if paging.position != Double(index) { turn(to: paging.nearestLeaf) }
        }
      }
      .onTapGesture { location in marginTap(at: location, width: size.width) }
      .allowsHitTesting(isOpen)

      PassportCover(passport: passport, angle: isOpen ? -180 : 0, tilt: tilt, swings: !reduceMotion)
        .contentShape(PassportShape.cover)
        .onTapGesture(perform: open)
        .simultaneousGesture(coverTilt)
        .allowsHitTesting(!isOpen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Growth Passport of \(passport.holder.name)"))
        .accessibilityHint(Text("Opens the passport"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .accessibilityHidden(isOpen)
    }
    .frame(width: size.width, height: size.height)
    .rotation3DEffect(.degrees(tilt.width), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    .rotation3DEffect(.degrees(-tilt.height), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
    .dynamicTypeSize(.large)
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

  // MARK: Chrome

  private var footer: some View {
    ZStack {
      Text("Tap to open")
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
        .opacity(isOpen ? 0 : 1)
        .accessibilityHidden(true)

      HStack(spacing: 14) {
        pageArrow("chevron.left", label: "Previous page", enabled: index > 0) { turn(to: index - 1) }
        Text("\(index + 1) OF \(leaves.count)")
          .font(DeepType.micro.monospacedDigit())
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
          .contentTransition(.numericText())
          .accessibilityLabel(Text("Page \(index + 1) of \(leaves.count)"))
        pageArrow("chevron.right", label: "Next page", enabled: index < lastIndex) { turn(to: index + 1) }
      }
      .opacity(isOpen ? 1 : 0)
      .allowsHitTesting(isOpen)
      .accessibilityHidden(!isOpen)
    }
    .frame(height: Self.footerHeight)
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

  private func pageDrag(width: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 10)
      .updating($isDraggingPage) { _, state, _ in state = true }
      .onChanged { value in
        paging.scrub(byFraction: Double(value.translation.width / width))
      }
      .onEnded { value in
        turn(to: paging.releaseTarget(fling: -Double(value.predictedEndTranslation.width / width)))
      }
  }

  private func marginTap(at location: CGPoint, width: CGFloat) {
    if location.x > width * 0.7, index < lastIndex {
      turn(to: index + 1)
    } else if location.x < width * 0.3, index > 0 {
      turn(to: index - 1)
    }
  }

  // MARK: Motion

  private func open() {
    guard !isOpen else { return }
    withAnimation(reduceMotion ? .passportCrossFade : .passportCoverSwing) {
      isOpen = true
    } completion: {
      paging.markSettled()
      focusedLeaf = leaves.indices.contains(index) ? leaves[index].id : nil
    }
  }

  private func turn(to target: Int) {
    withAnimation(reduceMotion ? .passportCrossFade : .passportPageTurn) {
      paging.settle(on: target)
    } completion: {
      paging.markSettled()
    }
  }
}

private struct PassportBookLeaf<Content: View>: View, Animatable {
  let index: Int
  var position: Double
  let swings: Bool
  @ViewBuilder let content: Content

  var animatableData: Double {
    get { position }
    set { position = newValue }
  }

  var body: some View {
    let turned = min(max(position - Double(index), 0), 1)
    let uncovered = min(max(position - Double(index - 1), 0), 1)
    let lift = swings ? sin(turned * .pi) : 0
    // Edge-on at the halfway point; past it the reader sees the leaf's back.
    let showsBack = swings && turned >= 0.5
    ZStack {
      PassportLeafSurface {
        content
      }
      .opacity(showsBack ? 0 : 1)
      PassportPaper()
        .opacity(showsBack ? 1 : 0)
        .accessibilityHidden(true)
    }
    .overlay {
      Color.deepPlum.opacity(index > 0 && swings ? (1 - uncovered) * 0.16 : 0)
        .allowsHitTesting(false)
    }
    .overlay {
      LinearGradient(
        colors: [Color.deepPlum.opacity(0), Color.deepPlum.opacity(0.16 * lift)],
        startPoint: .leading,
        endPoint: .trailing
      )
      .allowsHitTesting(false)
    }
    .clipShape(PassportShape.page)
    .opacity(swings ? 1 : 1 - turned)
    .shadow(color: Color.deepPlum.opacity(0.18 * lift), radius: lift > 0.01 ? 16 : 0, x: -6 * lift, y: 4)
    .rotation3DEffect(
      .degrees(swings ? -180 * turned : 0),
      axis: (x: 0, y: 1, z: 0),
      anchor: .leading,
      perspective: 0.45
    )
    // Unturned leaves stack with the first on top; turned leaves pile up on
    // the left with the latest on top.
    .zIndex(showsBack ? Double(index + 1) : -Double(index + 1))
  }
}

struct PassportLeafSurface<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    content
      .padding(.top, 26)
      .padding(.leading, 30)
      .padding(.trailing, 22)
      .padding(.bottom, 22)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .background { PassportPaper() }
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

#Preview("Book, open on the garden") {
  PassportBookView(passport: .twoYears, latestIssue: .sample, openAt: 1)
    .background { AtmosphereBackground() }
}
#endif
