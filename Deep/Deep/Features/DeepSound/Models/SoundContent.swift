import SwiftUI

/// A single track inside a collection.
///
/// `kind` distinguishes instrumental soundscapes from spoken-word guided
/// meditations. `audioURL` is the streaming source (served by the backend);
/// `accessTier` says which membership opens it, and `isLocked` is the server's
/// own verdict for the listener who asked (see `PremiumGate`). Ids are
/// server-assigned strings (a stable default is generated for fixtures/bridges).
struct SoundTrack: Identifiable, Hashable, Codable {
  enum Kind: Hashable, Codable {
    case instrumental
    case guided
  }

  let id: String
  let title: String
  let duration: TimeInterval
  var kind: Kind = .instrumental
  /// Streaming audio source. `nil` for fixture/preview content (no real audio).
  var audioURL: URL? = nil
  /// Which membership opens the track on its own. Its collection can ask for
  /// more (`PremiumGate.tier(of:in:)`).
  var accessTier: AccessTier = .free
  /// Whether the server withheld this track from the listener who fetched it.
  /// `nil` when the answer never came — an older server, or content cached
  /// before the field existed — and `PremiumGate` falls back to the client rule.
  /// Optional on purpose: it is read with `decodeIfPresent`, so playlists
  /// cached without it still decode.
  var isLocked: Bool? = nil

  init(
    id: String = UUID().uuidString,
    title: String,
    duration: TimeInterval,
    kind: Kind = .instrumental,
    audioURL: URL? = nil,
    accessTier: AccessTier = .free,
    isLocked: Bool? = nil
  ) {
    self.id = id
    self.title = title
    self.duration = duration
    self.kind = kind
    self.audioURL = audioURL
    self.accessTier = accessTier
    self.isLocked = isLocked
  }

  private enum CodingKeys: String, CodingKey {
    case id, title, duration, kind, audioURL, accessTier, isLocked
  }

  /// Read by hand so a playlist cached by an earlier build — which wrote
  /// `isPremium` and no tier — still decodes, as the DEEP Premium it meant.
  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    title = try container.decode(String.self, forKey: .title)
    duration = try container.decode(TimeInterval.self, forKey: .duration)
    kind = try container.decodeIfPresent(Kind.self, forKey: .kind) ?? .instrumental
    audioURL = try container.decodeIfPresent(URL.self, forKey: .audioURL)
    accessTier = try container.decodeIfPresent(AccessTier.self, forKey: .accessTier)
      ?? AccessTier(wire: nil, isPremium: try decoder.legacyIsPremium())
    isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked)
  }
}

/// A track together with the collection it came from.
///
/// A collection plays as a run of entries that all share one collection; a
/// playlist's entries each carry their own, so artwork and the origin line
/// follow the track rather than the queue it happens to be sitting in.
struct SoundQueueEntry: Hashable {
  let track: SoundTrack
  /// Where the track came from — its artwork and its name. Carries no tracks
  /// of its own when it arrives with a playlist.
  let collection: SoundCollection
}

/// A collection of tracks — DEEP Sound's equivalent of an album.
/// There is no surfaced creator; a collection stands on its own.
struct SoundCollection: Identifiable, Hashable, Codable {
  let id: String
  let title: String
  /// Short descriptor shown under the title, e.g. "Ocean field recording".
  let subtitle: String
  /// Tints the artwork and seeds the gradient fallback while the photo loads.
  let palette: ArtworkPalette
  /// Photograph shown beneath the palette wash. `nil` keeps the pure gradient.
  let imageURL: URL?
  /// Owning category id (from the backend). Empty for bridged/fixture content.
  var categoryId: String = ""
  /// Which membership opens the collection — and so every track in it.
  var accessTier: AccessTier = .free
  /// The server's verdict for the listener who fetched it; `nil` when it never
  /// said. Optional for the same cache-compatibility reason as the track's.
  var isLocked: Bool? = nil
  let tracks: [SoundTrack]

  init(
    id: String = UUID().uuidString,
    title: String,
    subtitle: String,
    palette: ArtworkPalette,
    imageURL: URL?,
    categoryId: String = "",
    accessTier: AccessTier = .free,
    isLocked: Bool? = nil,
    tracks: [SoundTrack]
  ) {
    self.id = id
    self.title = title
    self.subtitle = subtitle
    self.palette = palette
    self.imageURL = imageURL
    self.categoryId = categoryId
    self.accessTier = accessTier
    self.isLocked = isLocked
    self.tracks = tracks
  }

  private enum CodingKeys: String, CodingKey {
    case id, title, subtitle, palette, imageURL, categoryId, accessTier, isLocked, tracks
  }

  /// Read by hand for the same reason as `SoundTrack`'s: a cached blob from an
  /// earlier build carries `isPremium` instead of a tier.
  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    title = try container.decode(String.self, forKey: .title)
    subtitle = try container.decode(String.self, forKey: .subtitle)
    palette = try container.decode(ArtworkPalette.self, forKey: .palette)
    imageURL = try container.decodeIfPresent(URL.self, forKey: .imageURL)
    categoryId = try container.decodeIfPresent(String.self, forKey: .categoryId) ?? ""
    accessTier = try container.decodeIfPresent(AccessTier.self, forKey: .accessTier)
      ?? AccessTier(wire: nil, isPremium: try decoder.legacyIsPremium())
    isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked)
    tracks = try container.decode([SoundTrack].self, forKey: .tracks)
  }

  var trackCount: Int { tracks.count }
  var totalDuration: TimeInterval { tracks.reduce(0) { $0 + $1.duration } }
}

extension TimeInterval {
  /// Clock string like "4:05" used by track rows and the scrubber.
  var clockString: String {
    let total = Int(rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
  }

  /// Human duration like "32 min" for collection metadata.
  var minutesString: String {
    let minutes = max(1, Int((self / 60).rounded()))
    return String(localized: "\(minutes) min", bundle: .app, locale: .app)
  }
}
