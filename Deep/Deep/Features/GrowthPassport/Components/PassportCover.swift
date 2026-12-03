import SwiftUI

struct PassportCover: View, Animatable {
  /// The cover is one board with two sides. The book draws each side as its
  /// own layer: the front above the pages, the lining beneath them, so turned
  /// pages come to rest on top of the opened cover.
  enum Face {
    case front
    case lining
  }

  let passport: GrowthPassport
  var face: Face = .front
  /// 0 closed, -180 lying open to the left.
  var angle: Double
  var tilt: CGSize
  var swings = true

  var animatableData: AnimatablePair<Double, AnimatablePair<CGFloat, CGFloat>> {
    get { AnimatablePair(angle, AnimatablePair(tilt.width, tilt.height)) }
    set {
      angle = newValue.first
      tilt = CGSize(width: newValue.second.first, height: newValue.second.second)
    }
  }

  var body: some View {
    if swings {
      let swing = sin(min(max(-angle, 0), 180) * .pi / 180)
      // Edge-on at -90: the front faces the reader before it, the lining after.
      let facesReader = (face == .front) == (angle >= -90)
      Group {
        switch face {
        case .front: PassportCoverFront(passport: passport, tilt: tilt)
        case .lining: PassportCoverLining()
        }
      }
      .overlay { Color.deepPlum.opacity(0.18 * swing) }
      .clipShape(PassportShape.cover)
      .opacity(facesReader ? 1 : 0)
      .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
    } else {
      // Without the swing each side cross-fades at its resting place: the
      // front over the pages, the lining on the left of the spine.
      let opened = min(max(-angle / 180, 0), 1)
      switch face {
      case .front:
        PassportCoverFront(passport: passport, tilt: .zero)
          .clipShape(PassportShape.cover)
          .opacity(1 - opened)
      case .lining:
        PassportCoverLining()
          .clipShape(PassportShape.cover)
          .scaleEffect(x: -1, anchor: .leading)
          .opacity(opened)
      }
    }
  }
}

struct PassportCoverFront: View {
  let passport: GrowthPassport
  var tilt: CGSize = .zero

  @Environment(\.locale) private var locale

  private var plant: PassportPlant? { passport.selectedPlant }

  var body: some View {
    ZStack {
      leather
      stitching

      VStack(spacing: 0) {
        PassportWordmark(height: 30)
          .modifier(PassportFoil())
          .padding(.top, 58)
        Text("GROWTH PASSPORT")
          .font(DeepType.micro)
          .capsTracking(.passportCoverTracking)
          .modifier(PassportFoil())
          .padding(.top, 10)

        Spacer(minLength: 0)

        PassportMedallion(plant: plant, diameter: 150)
        if let stage = plant?.currentStage {
          Text(verbatim: stage.name)
            .font(DeepType.revealTitle)
            .modifier(PassportFoil())
            .padding(.top, 16)
        }
        if let plant {
          Text(verbatim: plant.tagline)
            .font(DeepType.caption)
            .foregroundStyle(Color.passportFoil.opacity(0.78))
            .padding(.top, 4)
        }

        Spacer(minLength: 0)

        Text(verbatim: passport.holder.name.uppercased(with: locale))
          .font(DeepType.micro)
          .capsTracking(.passportNameTracking)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
          .modifier(PassportDeboss())
          .padding(.horizontal, 32)
          .padding(.bottom, 48)
      }
      .padding(.leading, 16)
    }
  }

  private var leather: some View {
    ZStack {
      LinearGradient(
        colors: [.passportLeather, .passportLeatherShade],
        startPoint: .topTrailing,
        endPoint: .bottomLeading
      )
      RadialGradient(
        colors: [Color.passportLight.opacity(0.24), Color.passportLight.opacity(0)],
        center: UnitPoint(x: 0.72 + tilt.width / 60, y: 0.1 + tilt.height / 60),
        startRadius: 0,
        endRadius: 380
      )
      Image(uiImage: PassportTexture.leather)
        .resizable(resizingMode: .tile)
      HStack(spacing: 0) {
        LinearGradient(
          colors: [Color.deepPlum.opacity(0.28), Color.deepPlum.opacity(0.04)],
          startPoint: .leading,
          endPoint: .trailing
        )
        .frame(width: 24)
        LinearGradient(
          colors: [Color.passportLight.opacity(0), Color.passportLight.opacity(0.14), Color.passportLight.opacity(0)],
          startPoint: .leading,
          endPoint: .trailing
        )
        .frame(width: 8)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityHidden(true)
  }

  private var stitching: some View {
    let seam = UnevenRoundedRectangle(
      cornerRadii: RectangleCornerRadii(
        topLeading: .passportPageSpine,
        bottomLeading: .passportPageSpine,
        bottomTrailing: .passportStitchEdge,
        topTrailing: .passportStitchEdge
      ),
      style: .continuous
    )
    let thread = StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [5, 4])
    return ZStack {
      seam.stroke(Color.deepPlum.opacity(0.16), style: thread).offset(y: 1)
      seam.stroke(Color.passportLight.opacity(0.38), style: thread)
    }
    .padding(12)
    .padding(.leading, 20)
    .accessibilityHidden(true)
  }
}

struct PassportCoverLining: View {
  var body: some View {
    ZStack {
      Color.passportPaper
      GardenColor.meadow.opacity(0.45)
      PassportGuilloche()
        .stroke(GardenColor.sage.opacity(0.35), lineWidth: 0.6)
        .padding(40)
      Image(uiImage: PassportTexture.paper)
        .resizable(resizingMode: .tile)
    }
    .accessibilityHidden(true)
  }
}

struct PassportMedallion: View {
  let plant: PassportPlant?
  let diameter: CGFloat

  var body: some View {
    ZStack {
      Circle().fill(Color.passportPaper)
      ArtworkImage(
        url: plant?.currentStage?.artURL,
        colors: (plant?.palette ?? .mist).colors,
        cornerRadius: diameter / 2,
        placeholderSystemImage: "leaf.fill",
        bordered: false
      )
      .frame(width: diameter, height: diameter)
      // Stage art ships on an opaque white square; multiplied onto the cream
      // seat, the white becomes the seat.
      .blendMode(.multiply)
      Circle().fill(
        RadialGradient(
          colors: [Color.deepPlum.opacity(0), Color.deepPlum.opacity(0.14)],
          center: .center,
          startRadius: diameter * 0.36,
          endRadius: diameter / 2
        )
      )
      Circle().strokeBorder(.passportFoilGradient, lineWidth: 3)
      Circle().inset(by: 7).strokeBorder(Color.softLilac.opacity(0.5), lineWidth: 0.6)
    }
    .frame(width: diameter, height: diameter)
    .compositingGroup()
    .shadow(color: Color.passportPressShadow.opacity(0.45), radius: 3, x: 0, y: 2)
    .accessibilityHidden(true)
  }
}

struct PassportFoil: ViewModifier {
  func body(content: Content) -> some View {
    content
      .foregroundStyle(.passportFoilGradient)
      .shadow(color: Color.passportPressShadow.opacity(0.6), radius: 0.4, x: 0, y: 1.1)
      .shadow(color: Color.passportLight.opacity(0.4), radius: 0, x: 0, y: -0.6)
  }
}

struct PassportDeboss: ViewModifier {
  func body(content: Content) -> some View {
    content
      .foregroundStyle(.passportDeboss)
      .shadow(color: Color.passportLight.opacity(0.32), radius: 0, x: 0, y: 0.8)
      .shadow(color: Color.deepPlum.opacity(0.28), radius: 0, x: 0, y: -0.6)
  }
}

#if DEBUG
#Preview("Cover") {
  PassportCoverFront(passport: .sixMonths)
    .clipShape(PassportShape.cover)
    .frame(width: 300, height: 426)
    .padding()
    .background { AtmosphereBackground() }
}

#Preview("Cover, no plant") {
  PassportCoverFront(passport: .unplanted)
    .clipShape(PassportShape.cover)
    .frame(width: 300, height: 426)
    .padding()
    .background { AtmosphereBackground() }
}
#endif
