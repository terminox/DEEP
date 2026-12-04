#if EXPERIMENTS
import SwiftUI

/// The EEG artworks in Settings → Experiments. Each plays a `LiveSit`, so the same art
/// serves a live demo (simulated headband, looping) and a real sit on a Muse 2.
enum EEGArt: String, CaseIterable, Identifiable {
  case lantern
  case aurora
  case waveform
  case flower
  case watercolor

  var id: String { rawValue }

  var title: String {
    switch self {
    case .lantern: "Lantern Exhibition"
    case .aurora: "Aurora"
    case .waveform: "Waveform"
    case .flower: "Mindful Flower"
    case .watercolor: "Watercolor"
    }
  }

  var icon: String {
    switch self {
    case .lantern: "flame"
    case .aurora: "sparkles"
    case .waveform: "waveform.path.ecg"
    case .flower: "camera.macro"
    case .watercolor: "paintbrush.pointed"
    }
  }

  /// One line for the length picker.
  var promise: String {
    switch self {
    case .lantern: "A lantern rises every few seconds. Calm moments glow brighter."
    case .aurora: "The northern lights move with your brainwaves."
    case .waveform: "Your brainwaves as the headband reads them, explained."
    case .flower: "Each minute opens a new ring of petals."
    case .watercolor: "Each minute paints a new ring of your flower."
    }
  }

  /// Both sky scenes may turn sideways; everything else stays upright.
  var orientations: UIInterfaceOrientationMask {
    switch self {
    case .lantern, .aurora: .allButUpsideDown
    case .waveform, .flower, .watercolor: .portrait
    }
  }

  /// What the art is painted on, so the stage's controls stay readable.
  var chrome: ExperimentChrome {
    switch self {
    case .lantern, .aurora: .night
    case .waveform, .flower, .watercolor: .day
    }
  }

  @ViewBuilder
  func artwork(for sit: LiveSit) -> some View {
    switch self {
    case .lantern: LanternArtView(sit: sit)
    case .aurora: AuroraArtView(sit: sit)
    case .waveform: WaveformArtView(sit: sit)
    case .flower: FlowerArtView(sit: sit)
    case .watercolor: WatercolorArtView(sit: sit)
    }
  }
}

/// A dark scene or a pale one.
enum ExperimentChrome {
  case night
  case day

  var colorScheme: ColorScheme {
    switch self {
    case .night: .dark
    case .day: .light
    }
  }

  /// The stage's buttons and captions.
  var ink: Color {
    switch self {
    case .night: .moonCream
    case .day: .deepPlum
    }
  }
}

/// What Settings opens full screen.
enum ExperimentLaunch: Identifiable {
  case demo(EEGArt)
  case sit(EEGArt)

  var id: String {
    switch self {
    case .demo(let art): "demo.\(art.rawValue)"
    case .sit(let art): "sit.\(art.rawValue)"
    }
  }
}
#endif
