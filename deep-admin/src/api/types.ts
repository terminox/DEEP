export type Role = 'ADMIN' | 'USER'

// ---- Safe publish ----
//
// Every content row the admin edits can carry a staged change. `pending` is
// null when the row matches what the app is serving, and otherwise says how it
// differs. Publishing is what moves content; `isActive` is the separate lever
// for hiding LIVE content without deleting it.

export type DraftOp = 'CREATE' | 'UPDATE' | 'DELETE'

export type PendingMarker = {
  op: DraftOp
  changedFields: string[]
  stagedAt: string
}

export type Pending = { pending: PendingMarker | null }

export type ChangeArea = 'sound' | 'garden' | 'pause' | 'app'

export const CHANGE_AREA_LABELS: Record<ChangeArea, string> = {
  sound: 'DEEP Sound',
  garden: 'Mind Garden',
  pause: 'Global Pause',
  app: 'Remote config',
}

export type FieldDiff = {
  field: string
  before: unknown
  after: unknown
}

export type CascadeImpact = {
  noun: string
  count: number
}

export type PendingChange = {
  key: string
  entity: string
  entityId: string
  noun: string
  area: ChangeArea
  op: DraftOp
  label: string
  parentKey: string | null
  parentLabel: string | null
  stagedAt: string
  authorName: string
  fields: FieldDiff[]
  cascade: CascadeImpact[]
}

export type ValidationReport = {
  resolved: string[]
  /** Pulled in automatically because a selected change depends on them. */
  addedByDependency: string[]
  blockers: string[]
  warnings: string[]
}

export type PublishResult = {
  published: number
  refs: string[]
  warnings: string[]
}

export type DiscardResult = {
  discarded: number
  refs: string[]
}


export type Palette =
  | 'tide'
  | 'dusk'
  | 'bloom'
  | 'ember'
  | 'mist'
  | 'aurora'
  | 'dawn'

export const PALETTES: Palette[] = [
  'tide',
  'dusk',
  'bloom',
  'ember',
  'mist',
  'aurora',
  'dawn',
]

export type TrackKind = 'INSTRUMENTAL' | 'GUIDED'

export const TRACK_KINDS: TrackKind[] = ['INSTRUMENTAL', 'GUIDED']

// Who may open a piece of content. FREE < SUPPORTER < PREMIUM: a member opens
// everything up to their own tier.
export type AccessTier = 'FREE' | 'SUPPORTER' | 'PREMIUM'

export const ACCESS_TIERS: AccessTier[] = ['FREE', 'SUPPORTER', 'PREMIUM']

export const ACCESS_TIER_LABELS: Record<AccessTier, string> = {
  FREE: 'Free',
  SUPPORTER: 'Supporter',
  PREMIUM: 'Premium',
}

// A paid membership level (DEEP Supporter or DEEP Premium).
export type MembershipTier = 'SUPPORTER' | 'PREMIUM'

export const MEMBERSHIP_NAMES: Record<MembershipTier, string> = {
  SUPPORTER: 'DEEP Supporter',
  PREMIUM: 'DEEP Premium',
}

export type AdminUser = {
  id: string
  email: string
  displayName: string
  role: Role
  createdAt: string
  // Set while the member is suspended from peace messages: they can't post,
  // and theirs are out of every public feed. Null otherwise.
  suspendedAt: string | null
}

// Membership standing for one user (GET /admin/users/:id/membership).
export type MembershipSubscription = {
  entitlementId: string
  tier: MembershipTier
  productId: string
  store: string
  environment: string
  periodType: string
  expiresAt: string | null
  gracePeriodExpiresAt: string | null
  willRenew: boolean
  billingIssueDetectedAt: string | null
  unsubscribedAt: string | null
  revokedAt: string | null
  lastEventAt: string
  updatedAt: string
}

export type MembershipEvent = {
  id: string
  type: string
  environment: string
  outcome: string
  eventAt: string
  receivedAt: string
}

export type Membership = {
  // DEEP Premium is active (kept for store builds that predate DEEP Supporter).
  active: boolean
  // The highest active tier; null when none.
  tier: MembershipTier | null
  inGracePeriod: boolean
  subscription: MembershipSubscription | null
  events: MembershipEvent[]
}

// Friends who joined through invites, across everyone
// (GET /admin/invites/stats).
export type InviteStats = {
  joined: number
  // Of those, the ones who finished a first practice.
  practised: number
}

// One member's invites (GET /admin/users/:id/invites).
export type UserInvites = {
  invitedBy: { id: string; displayName: string } | null
  joined: number
  practised: number
}

export type Category = Pending & {
  id: string
  slug: string
  title: string
  displayOrder: number
  isActive: boolean
  collectionCount: number
}

export type Collection = Pending & {
  id: string
  categoryId: string
  title: string
  subtitle: string
  palette: Palette
  imageUrl: string | null
  accessTier: AccessTier
  isActive: boolean
  displayOrder: number
  trackCount: number
}

export type Track = Pending & {
  id: string
  title: string
  durationSeconds: number
  kind: TrackKind
  audioUrl: string | null
  accessTier: AccessTier
  isActive: boolean
  displayOrder: number
  lyricsLanguages: string[]
  teacherId: string | null
}

export type SoundTeacher = Pending & {
  id: string
  name: string
  bio: string | null
  imageUrl: string | null
  trackCount: number
}

export type CollectionDetail = Pending & {
  id: string
  categoryId: string
  title: string
  subtitle: string
  palette: Palette
  imageUrl: string | null
  accessTier: AccessTier
  isActive: boolean
  displayOrder: number
  tracks: Track[]
}

export type Lyrics = Pending & {
  id: string
  trackId: string
  languageCode: string
  content: string
}

export type StageAssetKind = 'mascot' | 'mascotBg' | 'heroVideo'

export type Plant = Pending & {
  id: string
  name: string
  tagline: string
  imageUrl: string | null
  palette: Palette
  displayOrder: number
  accessTier: AccessTier
  isDefault: boolean
  isActive: boolean
  stageCount?: number
}

export type PlantStage = Pending & {
  id: string
  plantId: string
  name: string
  displayOrder: number
  sunlightRequired: number
  mascotUrl: string | null
  mascotBgUrl: string | null
  heroVideoUrl: string | null
}

export type PlantDetail = Pending & {
  id: string
  name: string
  tagline: string
  imageUrl: string | null
  palette: Palette
  displayOrder: number
  accessTier: AccessTier
  isDefault: boolean
  isActive: boolean
  stages: PlantStage[]
}

// Server-side switches the apps read without a release. A singleton, staged
// and published like content; the app only ever sees the published row.
export type RemoteConfig = Pending & {
  id: number
  // Shows the DEEP Premium paywall as an onboarding step after sign-up.
  onboardingPaywall: boolean
  // Shows "Forgot password?" on log in. Needs reset email set up on the API.
  passwordReset: boolean
  // Gives hearts to both sides after an invited member's first practice.
  inviteHearts: boolean
  updatedAt: string
}

// What every session of the day shares. *When* they happen is `PauseSlot`.
export type PauseConfig = Pending & {
  id: number
  timezone: string
  lobbyAudioPath: string
  // Measured off lobbyAudioPath by the server. DJ Fuku's nightly set runs
  // lobbyStart -> lobbyStart + this, and the app's ON AIR badge follows it.
  lobbyDurationSeconds: number
  meditationAudioPath: string
  // Measured off meditationAudioPath by the server. The meditation phase runs
  // meditationStart -> meditationStart + this, so there is no separate end time.
  meditationDurationSeconds: number
  updatedAt: string
}

// One daily session, times only: every session of the day shares the timezone,
// both tracks and their measured lengths. Sorted by meditationStart everywhere,
// because a session's place in the day is its clock, not a display order.
export type PauseSlot = Pending & {
  id: string
  lobbyStart: string
  welcomeStart: string
  meditationStart: string
  windowEnd: string
  updatedAt: string
}

export type PauseWelcomeMessage = Pending & {
  id: string
  text: string
  displayOrder: number
  isActive: boolean
}

export type PauseIntentionOption = Pending & {
  id: string
  key: string
  label: string
  displayOrder: number
  isActive: boolean
}

export type PeaceMessageStatus = 'PUBLISHED' | 'HIDDEN'

export const PEACE_MESSAGE_STATUSES: PeaceMessageStatus[] = [
  'PUBLISHED',
  'HIDDEN',
]

export type AdminPeaceMessage = {
  id: string
  userId: string | null
  displayName: string
  countryISO: string | null
  text: string
  intention: string | null
  status: PeaceMessageStatus
  pauseDate: string
  createdAt: string
  // Distinct members who reported it since an admin last decided on it
  // (Publish or Hide). Enough of them hide it automatically.
  reportCount: number
  // Every report ever made on it, reviewed or not.
  totalReportCount: number
  // `reportCount` split by the reason each reporter chose.
  reasons: Record<ReportReason, number>
  // The author is suspended from peace messages. False once they deleted
  // their account (`userId` is null then).
  authorSuspended: boolean
}

export type ReportReason = 'OFFENSIVE' | 'HARASSMENT' | 'SPAM' | 'OTHER'

// In the order the app offers them.
export const REPORT_REASON_LABELS: Record<ReportReason, string> = {
  OFFENSIVE: 'Offensive',
  HARASSMENT: 'Harassment',
  SPAM: 'Spam',
  OTHER: 'Other',
}

export type PauseDayStats = {
  intentions: Record<string, number>
  moods: Record<string, number>
  total: number
}

export type PauseStats = {
  days: number
  byDate: Record<string, PauseDayStats>
}

export type LoginResponse = {
  user: AdminUser
  accessToken: string
  refreshToken: string
  expiresIn: number
}

export type ApiError = {
  error: {
    code: string
    message: string
    issues?: unknown
  }
}

export type UploadedMedia = {
  path: string // relative /media/... path to store on the row
  url: string // absolute URL, for immediate preview
  durationSeconds: number | null // audio only; measured server-side, null if unreadable
}
