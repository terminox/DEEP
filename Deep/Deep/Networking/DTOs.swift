import Foundation

/// Wire shapes for the DEEP API. These mirror the backend's JSON exactly
/// (camelCase, so no key strategy needed) and are mapped into the app's domain
/// models by each repository — keeping transport concerns out of the UI types.

// MARK: - Errors

struct APIErrorEnvelope: Decodable {
  struct Body: Decodable {
    let code: String
    let message: String
  }
  let error: Body
}

// MARK: - Request bodies
// Typed so they encode as concrete Encodable values — passing a dictionary
// literal where `any Encodable` is expected makes Swift infer `[String: Any]`,
// which is not Encodable.

struct SignupRequestDTO: Encodable {
  let email: String
  let password: String
  let displayName: String
}

struct LoginRequestDTO: Encodable {
  let email: String
  let password: String
}

struct ForgotPasswordRequestDTO: Encodable {
  let email: String
}

struct ResetPasswordRequestDTO: Encodable {
  let email: String
  let code: String
  let password: String
}

struct RefreshRequestDTO: Encodable {
  let refreshToken: String
}

struct OnboardingPutDTO: Encodable {
  let quizAnswers: [String: String]
  let mindTree: String?
  let completed: Bool
}

// MARK: - Auth

struct UserDTO: Decodable {
  let id: String
  let email: String
  let displayName: String
  let role: String
}

struct AuthResponseDTO: Decodable {
  let user: UserDTO
  let accessToken: String
  let refreshToken: String
  let expiresIn: Int
  /// DEEP Premium, sent beside `user`. Optional so an older server decodes.
  let entitlement: EntitlementDTO?
}

struct TokenResponseDTO: Decodable {
  let accessToken: String
  let refreshToken: String
  let expiresIn: Int
}

struct MeResponseDTO: Decodable {
  let user: UserDTO
  /// DEEP Premium, sent beside `user`. Optional so an older server decodes.
  let entitlement: EntitlementDTO?
}

/// The server's membership answer for the caller. Everything past `active`
/// is optional, read with defaults by `ServerEntitlement(dto:)`, so a leaner
/// server still decodes.
struct EntitlementDTO: Decodable {
  /// DEEP Premium is active — what every earlier app build reads it as.
  let active: Bool
  /// The highest active membership, SUPPORTER | PREMIUM, or null. Absent from
  /// an older server, which only knew DEEP Premium.
  let tier: String?
  let productId: String?
  /// ISO 8601.
  let expiresAt: String?
  let willRenew: Bool?
  let periodType: String?
  let inGracePeriod: Bool?
  let store: String?
}

/// `POST /me/entitlement/refresh`.
struct EntitlementResponseDTO: Decodable {
  let entitlement: EntitlementDTO
}

struct OKResponseDTO: Decodable {
  let ok: Bool?
}

// MARK: - Onboarding

struct OnboardingConfigDTO: Decodable {
  struct Option: Decodable {
    let id: String
    let title: String
    let subtitle: String?
    let palette: String
  }
  struct Question: Decodable {
    let id: String
    let prompt: String
    let options: [Option]
  }
  struct Tree: Decodable {
    let id: String
    let name: String
    let tagline: String
    let imageUrl: String?
    let palette: String
  }
  let questions: [Question]
  let mindTrees: [Tree]
  /// Optional so an app on a server older than the switch still decodes; a
  /// missing value means no paywall step.
  let showPaywall: Bool?
  /// Same reasoning: missing means "Forgot password?" stays hidden.
  let showForgotPassword: Bool?
  /// Same reasoning: missing means sign-up doesn't mention hearts for invites.
  let inviteHearts: Bool?
}

struct OnboardingProfileDTO: Decodable {
  let quizAnswers: [String: String]
  let mindTree: String?
  let completed: Bool
}

// MARK: - DEEP Sound

struct TrackDTO: Decodable {
  let id: String
  let title: String
  let durationSeconds: Int
  let kind: String // INSTRUMENTAL | GUIDED
  let audioUrl: String?
  /// FREE | SUPPORTER | PREMIUM. Optional so an older server, which only
  /// sends `isPremium`, still decodes.
  let accessTier: String?
  let isPremium: Bool
  /// The server's verdict for this caller: `audioUrl` is null when true.
  /// Optional so an older server, which never sends it, still decodes.
  let isLocked: Bool?
  let displayOrder: Int
  let lyricsLanguages: [String]?
  /// An id into the collection's `teachers`. Optional so an older server,
  /// which never sends it, still decodes.
  let teacherId: String?
}

struct TeacherDTO: Decodable {
  let id: String
  let name: String
  let bio: String?
  let imageUrl: String?
}

struct CollectionDTO: Decodable {
  let id: String
  let categoryId: String
  let title: String
  let subtitle: String
  let palette: String
  let imageUrl: String?
  /// FREE | SUPPORTER | PREMIUM. Optional, as on `TrackDTO`.
  let accessTier: String?
  let isPremium: Bool
  /// The server's verdict for this caller. Optional, as on `TrackDTO`.
  let isLocked: Bool?
  let displayOrder: Int
  let trackCount: Int?
  let tracks: [TrackDTO]?
  /// The teachers of the visible tracks, by first appearance. Optional, as on
  /// `TrackDTO.teacherId`.
  let teachers: [TeacherDTO]?
}

struct CategoryDTO: Decodable {
  let id: String
  let slug: String
  let title: String
  let displayOrder: Int
  let collections: [CollectionDTO]?
}

struct SoundHomeDTO: Decodable {
  let categories: [CategoryDTO]
}

/// `GET /sound/collections/:id`.
struct CollectionResponseDTO: Decodable {
  let collection: CollectionDTO
}

struct CollectionDetailDTO: Decodable {
  let collection: CollectionDTO
}

// MARK: - Global Pause home

struct PauseSectionDTO: Decodable {
  let key: String
  let title: String
  let personalized: Bool?
  let collections: [CollectionDTO]
}

struct PauseHomeDTO: Decodable {
  let sections: [PauseSectionDTO]
  let categories: [CategoryDTO]
}

struct LyricsDTO: Decodable {
  let id: String
  let trackId: String
  let languageCode: String
  let content: String
}

struct LyricsResponseDTO: Decodable {
  let lyrics: [LyricsDTO]
}

// MARK: - Practice

struct PracticeSessionDTO: Codable {
  let id: String
  let title: String
  let durationSeconds: Int
  let completedAt: String
}

struct PracticeSyncRequestDTO: Encodable {
  let sessions: [PracticeSessionDTO]
}

struct PracticeSyncResponseDTO: Decodable {
  let synced: [String]
  // Awards settled by this sync — one outcome per newly-stored session — plus
  // the post-award wallet/plant snapshots. All optional: an older server
  // simply syncs without awarding.
  let awards: [AwardOutcomeDTO]?
  let wallet: WalletDTO?
  let plant: PlantProgressDTO?
}

struct PracticeSessionsResponseDTO: Decodable {
  let sessions: [PracticeSessionDTO]
  /// "YYYY-MM-DD" days (the member's own calendar) that other practice kept —
  /// tracks listened to their end, counted Global Pauses. Optional: older
  /// servers send sessions only.
  let activityDays: [String]?
}

// MARK: - Global Pause event
// Dates travel as ISO-8601 strings and are parsed in the repository mapping,
// matching the rest of this file (no decoder date strategy is configured).

struct PauseScheduleDTO: Decodable {
  struct Phase: Decodable {
    let key: String // lobby | welcome | meditation | feedback
    let startsAt: String
    let endsAt: String
  }
  struct Intention: Decodable {
    let key: String
    let label: String
  }
  let serverNow: String
  let pauseDate: String
  let timezone: String
  let phases: [Phase]
  let lobbyAudioUrl: String?
  // Absent on servers from before Fuku's lounge set had a length of its own.
  let lobbyDurationSeconds: Int?
  let meditationAudioUrl: String?
  let meditationDurationSeconds: Int
  // When the meditation *after* this one begins. Absent on servers from before
  // a day could hold more than one pause; see `PauseSchedule`.
  let nextMeditationStartsAt: String?
  let welcomeMessages: [String]
  let intentions: [Intention]
}

struct PeaceMessageDTO: Decodable {
  let id: String
  let displayName: String
  let countryISO: String?
  let text: String
  // The word the message was tagged with. Absent on older servers and on
  // messages left untagged.
  let intention: String?
  let createdAt: String
  /// True only when the signed-in caller wrote it. Older servers omit it, and
  /// anonymous callers always get false.
  let isMine: Bool

  private enum CodingKeys: String, CodingKey {
    case id, displayName, countryISO, text, intention, createdAt, isMine
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    displayName = try container.decode(String.self, forKey: .displayName)
    countryISO = try container.decodeIfPresent(String.self, forKey: .countryISO)
    text = try container.decode(String.self, forKey: .text)
    intention = try container.decodeIfPresent(String.self, forKey: .intention)
    createdAt = try container.decode(String.self, forKey: .createdAt)
    isMine = try container.decodeIfPresent(Bool.self, forKey: .isMine) ?? false
  }
}

struct PauseLiveDTO: Decodable {
  struct CountryCount: Decodable {
    let iso: String
    let count: Int
  }
  struct Join: Decodable {
    let iso: String
    let at: String
    // Privacy-rounded join coordinates; absent when IP geolocation missed
    // (the client falls back to the country centroid).
    let lat: Double?
    let lon: Double?
  }
  struct Point: Decodable {
    let lat: Double
    let lon: Double
    let count: Int
  }
  let serverNow: String
  let participantCount: Int
  let byCountry: [CountryCount]
  // Continent codes ("AS", "EU", "NA"…) rather than countries. Optional:
  // older servers omit it and the client folds `byCountry` itself.
  let byContinent: [CountryCount]?
  // Server-clustered participant locations (≤96, privacy-rounded). Optional:
  // older servers omit both and the client keeps the country-glow path.
  let points: [Point]?
  let unlocatedByCountry: [CountryCount]?
  let recentJoins: [Join]
}

struct PauseMessagesResponseDTO: Decodable {
  let serverNow: String
  let messages: [PeaceMessageDTO]
  let nextCursor: String?
}

struct PauseMessagePostResponseDTO: Decodable {
  let message: PeaceMessageDTO
  let serverNow: String
  // The first peace message of the night earns an award; every later message
  // (and every older server) omits all three.
  let award: AwardOutcomeDTO?
  let wallet: WalletDTO?
  let plant: PlantProgressDTO?
}

struct PauseHeartbeatRequestDTO: Encodable {
  let presenceId: String
  let countryISO: String?
}

struct PauseHeartbeatResponseDTO: Decodable {
  struct Location: Decodable {
    let lat: Double
    let lon: Double
  }
  // The caller's own resolved (privacy-rounded) location; null when the
  // server couldn't place the IP. Absent entirely on older servers.
  let location: Location?
}

struct PeaceMessagePostRequestDTO: Encodable {
  let text: String
  let countryISO: String?
  let intention: String?
}

struct PauseReflectionRequestDTO: Encodable {
  let intention: String?
  let mood: String?
}

// MARK: - Peace message moderation

struct PeaceMessageReportRequestDTO: Encodable {
  let reason: String
}

struct BlockedMemberDTO: Decodable {
  let id: String
  let displayName: String
  let createdAt: String
}

struct BlockAuthorResponseDTO: Decodable {
  /// Null when the author's account no longer exists.
  let block: BlockedMemberDTO?
}

struct BlockedMembersResponseDTO: Decodable {
  let blocks: [BlockedMemberDTO]
}

// MARK: - Invites

struct InviteAcceptRequestDTO: Encodable {
  let code: String
}

struct FriendDTO: Decodable {
  let id: String
  let displayName: String
  let joinedAt: String
}

struct FriendCircleDTO: Decodable {
  let code: String
  let giftHearts: Int
  let heartsReceived: Int
  let canAcceptInvite: Bool
  let invitedBy: FriendDTO?
  let friends: [FriendDTO]
}

// MARK: - Garden & rewards
// Every award-bearing response carries the same trio: the award outcome(s),
// plus sibling `wallet` and `plant` snapshots with the ABSOLUTE post-award
// figures. All new fields are optional so an older server stays decodable.

struct PlantStageDTO: Decodable {
  let id: String
  let name: String
  /// Cumulative sunlight to REACH this stage; first stage is 0.
  let sunlightRequired: Int
  let mascotUrl: String?
  let mascotBgUrl: String?
  let heroVideoUrl: String?
}

struct PlantDTO: Decodable {
  let id: String
  let name: String
  let tagline: String?
  let imageUrl: String?
  let palette: String?
  let stages: [PlantStageDTO]?
  /// FREE | SUPPORTER | PREMIUM. Optional so an older server decodes.
  let accessTier: String?
  /// Any membership needed (`accessTier` isn't FREE). Optional so an older
  /// server decodes.
  let isPremium: Bool?
  /// The server's verdict for this caller — never true for a plant they
  /// already grow (grandfathered). Optional so an older server decodes.
  let isLocked: Bool?
}

struct WalletDTO: Decodable {
  let heartsBalance: Int
  let heartsEarned: Int?
  let heartsGiven: Int?
  let earnedToday: Int?
  let remainingToday: Int?
  let dailyCap: Int?
  let givenByCategory: [String: Int]?
}

/// The credited plant's post-award progress.
struct PlantProgressDTO: Decodable {
  let plantId: String
  let sunlight: Int
  let currentStageIndex: Int?
}

struct AwardOutcomeDTO: Decodable {
  let kind: String?
  let granted: Bool?
  let heartsGranted: Int?
  let sunlightGranted: Int?
  let plantId: String?
  /// Why the award was withheld: "daily_cap" | "kind_cap" | "duplicate".
  let cappedBy: String?
}

struct GardenStateDTO: Decodable {
  let selectedPlant: PlantDTO?
  /// Sunlight banked into the selected plant.
  let sunlight: Int?
  let currentStageIndex: Int?
  /// The selected plant's stages, when not nested inside `selectedPlant`.
  let stages: [PlantStageDTO]?
  /// Lifetime sunlight per plant id — the picker shows every plant at its
  /// own earned stage.
  let sunlightByPlant: [String: Int]?
}

struct GardenResponseDTO: Decodable {
  let garden: GardenStateDTO
  let wallet: WalletDTO?
}

struct PlantsResponseDTO: Decodable {
  let plants: [PlantDTO]
}

struct WalletResponseDTO: Decodable {
  let wallet: WalletDTO
}

struct SelectPlantRequestDTO: Encodable {
  let plantId: String
}

struct SpendHeartsRequestDTO: Encodable {
  /// Client-generated UUID — the idempotency key for a safe retry.
  let id: String
  let amount: Int
  let category: String
  let projectId: String?
}

struct ListenRequestDTO: Encodable {
  let trackId: String
  /// When playback finished on the device (ISO-8601 with offset), so a report
  /// that waited in the offline queue still lands on the day it was earned.
  let completedAt: String?
}

/// The day's listen tally riding `POST /me/sound/listens`.
struct ListenTallyDTO: Decodable {
  /// The local day the listen was judged against ("YYYY-MM-DD").
  let dayKey: String
  /// Track hearts earned that day, this listen included.
  let earned: Int
  /// The day's track-heart allowance.
  let perDay: Int
}

/// `POST /me/sound/listens`. `award` and `listens` are both null when the
/// listen finished too long ago (or too far ahead) for the server to place.
struct ListenResponseDTO: Decodable {
  let award: AwardOutcomeDTO?
  let listens: ListenTallyDTO?
  let wallet: WalletDTO?
  let plant: PlantProgressDTO?
}

/// `POST /me/pause/award` — the explicit attendance claim.
struct PauseAwardResponseDTO: Decodable {
  let eligible: Bool?
  let award: AwardOutcomeDTO?
  let wallet: WalletDTO?
  let plant: PlantProgressDTO?
  let serverNow: String?
}

// MARK: - Playlists

/// One saved sound. The origin `collection` arrives without its tracks — a row
/// needs its artwork and its name, nothing more.
struct PlaylistItemDTO: Decodable {
  let id: String
  let savedAt: String
  let track: TrackDTO
  let collection: CollectionDTO
}

struct PlaylistDTO: Decodable {
  let id: String
  let name: String
  let isDefault: Bool
  let trackCount: Int
  let updatedAt: String
  let items: [PlaylistItemDTO]?
}

/// `GET /me/playlists` — every playlist with its items, in one call.
struct PlaylistsResponseDTO: Decodable {
  let playlists: [PlaylistDTO]
}

/// What saving and removing a sound both answer with: the whole playlist,
/// so the client reconciles against server truth rather than guessing.
struct PlaylistResponseDTO: Decodable {
  let playlist: PlaylistDTO
}

// MARK: - Request bodies (playlists)

struct SaveTrackRequestDTO: Encodable {
  let trackId: String
}

// MARK: - Moods

/// One day's colour as the server keeps it. `tone` stays a string here so an
/// unknown tone from a newer server drops one row instead of failing the list.
struct MoodEntryDTO: Decodable {
  let dayKey: String
  let tone: String
  let note: String?
  let updatedAt: String?
}

/// `GET /me/moods` — every entry the member kept, oldest first.
struct MoodEntriesResponseDTO: Decodable {
  let entries: [MoodEntryDTO]
}

/// `PUT /me/moods/:dayKey` — the entry as stored.
struct MoodEntryResponseDTO: Decodable {
  let entry: MoodEntryDTO
}

/// A PUT replaces both fields, so `note` is always sent, `null` when absent.
struct KeepMoodRequestDTO: Encodable {
  let tone: String
  let note: String?

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(tone, forKey: .tone)
    try container.encode(note, forKey: .note)
  }

  private enum CodingKeys: String, CodingKey {
    case tone
    case note
  }
}
