import type { AxiosProgressEvent } from 'axios'
import { http } from './http'
import type { MediaKind } from '../lib/mediaKinds'
import type {
  AccessTier,
  AdminPeaceMessage,
  AdminUser,
  Category,
  Collection,
  CollectionDetail,
  DiscardResult,
  InviteStats,
  LoginResponse,
  Lyrics,
  Membership,
  Palette,
  PauseConfig,
  PauseIntentionOption,
  PauseSlot,
  PauseStats,
  PauseWelcomeMessage,
  PeaceMessageStatus,
  PendingChange,
  Plant,
  PlantDetail,
  PlantStage,
  StageAssetKind,
  PublishResult,
  RemoteConfig,
  SoundTeacher,
  Track,
  TrackKind,
  UploadedMedia,
  UserInvites,
  ValidationReport,
} from './types'

// Axios sets the multipart boundary itself for a FormData body, so no
// Content-Type is set here. onUploadProgress measures bytes *sent* - it hits
// 100% while the server is still writing to storage, so callers must keep
// showing "uploading" until the promise resolves.
function uploadConfig(onProgress?: (percent: number) => void) {
  return {
    onUploadProgress: onProgress
      ? (e: AxiosProgressEvent) => {
          if (e.total) onProgress(Math.round((e.loaded * 100) / e.total))
        }
      : undefined,
  }
}

// ---- Media ----
export async function uploadMedia(
  kind: MediaKind,
  file: File,
  onProgress?: (percent: number) => void
): Promise<UploadedMedia> {
  const form = new FormData()
  form.append('file', file)
  const { data } = await http.post<{ media: UploadedMedia }>(
    `/admin/media/${kind}`,
    form,
    uploadConfig(onProgress)
  )
  return data.media
}

// ---- Auth ----
export async function login(
  email: string,
  password: string
): Promise<LoginResponse> {
  const { data } = await http.post<LoginResponse>('/admin/auth/login', {
    email,
    password,
  })
  return data
}

// ---- Users ----
export async function listUsers(): Promise<AdminUser[]> {
  const { data } = await http.get<{ users: AdminUser[] }>('/admin/users')
  return data.users
}

// Suspend or restore a member's peace messages. Takes effect immediately.
export async function setUserSuspended(
  userId: string,
  suspended: boolean
): Promise<AdminUser> {
  const { data } = await http.patch<{ user: AdminUser }>(
    `/admin/users/${encodeURIComponent(userId)}`,
    { suspended }
  )
  return data.user
}

// Membership standing for one user. Loaded on demand from the Users page;
// the list itself never carries subscription state.
export async function getUserMembership(userId: string): Promise<Membership> {
  const { data } = await http.get<{ membership: Membership }>(
    `/admin/users/${encodeURIComponent(userId)}/membership`,
  )
  return data.membership
}

export async function getUserInvites(userId: string): Promise<UserInvites> {
  const { data } = await http.get<{ invites: UserInvites }>(
    `/admin/users/${encodeURIComponent(userId)}/invites`,
  )
  return data.invites
}

// ---- Invites ----
export async function getInviteStats(): Promise<InviteStats> {
  const { data } = await http.get<{ stats: InviteStats }>('/admin/invites/stats')
  return data.stats
}

// ---- Categories ----
export async function listCategories(): Promise<Category[]> {
  const { data } = await http.get<{ categories: Category[] }>(
    '/admin/categories'
  )
  return data.categories
}

export type CategoryInput = {
  slug?: string
  title?: string
  displayOrder?: number
  isActive?: boolean
}

export async function createCategory(
  body: { slug: string; title: string; displayOrder?: number }
): Promise<Category> {
  const { data } = await http.post<{ category: Category }>(
    '/admin/categories',
    body
  )
  return data.category
}

export async function updateCategory(
  id: string,
  body: CategoryInput
): Promise<Category> {
  const { data } = await http.patch<{ category: Category }>(
    `/admin/categories/${id}`,
    body
  )
  return data.category
}

export async function deleteCategory(id: string): Promise<void> {
  await http.delete(`/admin/categories/${id}`)
}

export async function reorderCategories(ids: string[]): Promise<void> {
  await http.post('/admin/categories/reorder', { ids })
}

// ---- Collections ----
export async function listCollections(
  categoryId?: string
): Promise<Collection[]> {
  const { data } = await http.get<{ collections: Collection[] }>(
    '/admin/collections',
    { params: categoryId ? { categoryId } : undefined }
  )
  return data.collections
}

export async function getCollection(id: string): Promise<CollectionDetail> {
  const { data } = await http.get<{ collection: CollectionDetail }>(
    `/admin/collections/${id}`
  )
  return data.collection
}

export type CollectionInput = {
  categoryId?: string
  title?: string
  subtitle?: string
  palette?: Palette
  imageUrl?: string | null
  accessTier?: AccessTier
  isActive?: boolean
  displayOrder?: number
}

export async function createCollection(body: {
  categoryId: string
  title: string
  subtitle: string
  palette: Palette
  imageUrl?: string
  accessTier?: AccessTier
  displayOrder?: number
}): Promise<Collection> {
  const { data } = await http.post<{ collection: Collection }>(
    '/admin/collections',
    body
  )
  return data.collection
}

export async function updateCollection(
  id: string,
  body: CollectionInput
): Promise<Collection> {
  const { data } = await http.patch<{ collection: Collection }>(
    `/admin/collections/${id}`,
    body
  )
  return data.collection
}

export async function deleteCollection(id: string): Promise<void> {
  await http.delete(`/admin/collections/${id}`)
}

export async function reorderCollections(ids: string[]): Promise<void> {
  await http.post('/admin/collections/reorder', { ids })
}

// ---- Teachers ----
export async function listTeachers(): Promise<SoundTeacher[]> {
  const { data } = await http.get<{ teachers: SoundTeacher[] }>(
    '/admin/teachers'
  )
  return data.teachers
}

export type TeacherInput = {
  name?: string
  bio?: string | null
  imageUrl?: string | null
}

export async function createTeacher(body: TeacherInput): Promise<SoundTeacher> {
  const { data } = await http.post<{ teacher: SoundTeacher }>(
    '/admin/teachers',
    body
  )
  return data.teacher
}

export async function updateTeacher(
  id: string,
  body: TeacherInput
): Promise<SoundTeacher> {
  const { data } = await http.patch<{ teacher: SoundTeacher }>(
    `/admin/teachers/${id}`,
    body
  )
  return data.teacher
}

export async function deleteTeacher(id: string): Promise<void> {
  await http.delete(`/admin/teachers/${id}`)
}

// ---- Tracks ----
export async function createTrack(body: {
  collectionId: string
  title: string
  durationSeconds: number
  kind?: TrackKind
  accessTier?: AccessTier
  displayOrder?: number
}): Promise<Track> {
  const { data } = await http.post<{ track: Track }>('/admin/tracks', body)
  return data.track
}

export type TrackInput = {
  title?: string
  durationSeconds?: number
  kind?: TrackKind
  accessTier?: AccessTier
  isActive?: boolean
  displayOrder?: number
  teacherId?: string | null
}

export async function updateTrack(
  id: string,
  body: TrackInput
): Promise<Track> {
  const { data } = await http.patch<{ track: Track }>(
    `/admin/tracks/${id}`,
    body
  )
  return data.track
}

export async function deleteTrack(id: string): Promise<void> {
  await http.delete(`/admin/tracks/${id}`)
}

export async function reorderTracks(ids: string[]): Promise<void> {
  await http.post('/admin/tracks/reorder', { ids })
}

export async function uploadTrackAudio(
  id: string,
  file: File,
  onProgress?: (percent: number) => void
): Promise<Track> {
  const form = new FormData()
  form.append('file', file)
  const { data } = await http.post<{ track: Track }>(
    `/admin/tracks/${id}/audio`,
    form,
    uploadConfig(onProgress)
  )
  return data.track
}

// ---- Plants ----
export async function listPlants(): Promise<Plant[]> {
  const { data } = await http.get<{ plants: Plant[] }>('/admin/plants')
  return data.plants
}

export async function getPlant(id: string): Promise<PlantDetail> {
  const { data } = await http.get<{ plant: PlantDetail }>(`/admin/plants/${id}`)
  return data.plant
}

export type PlantInput = {
  name?: string
  tagline?: string
  palette?: Palette
  imageUrl?: string | null
  accessTier?: AccessTier
  isDefault?: boolean
  isActive?: boolean
  displayOrder?: number
}

export async function createPlant(body: {
  id: string
  name: string
  tagline: string
  palette: Palette
  accessTier?: AccessTier
  isDefault?: boolean
  isActive?: boolean
  displayOrder?: number
}): Promise<PlantDetail> {
  const { data } = await http.post<{ plant: PlantDetail }>('/admin/plants', body)
  return data.plant
}

export async function updatePlant(
  id: string,
  body: PlantInput
): Promise<PlantDetail> {
  const { data } = await http.patch<{ plant: PlantDetail }>(
    `/admin/plants/${id}`,
    body
  )
  return data.plant
}

export async function deletePlant(id: string): Promise<void> {
  await http.delete(`/admin/plants/${id}`)
}

export async function reorderPlants(ids: string[]): Promise<void> {
  await http.post('/admin/plants/reorder', { ids })
}

export async function uploadPlantImage(
  id: string,
  file: File,
  onProgress?: (percent: number) => void
): Promise<Plant> {
  const form = new FormData()
  form.append('file', file)
  const { data } = await http.post<{ plant: Plant }>(
    `/admin/plants/${id}/image`,
    form,
    uploadConfig(onProgress)
  )
  return data.plant
}

// ---- Plant stages ----
export async function createStage(
  plantId: string,
  body: { name: string; sunlightRequired: number; displayOrder?: number }
): Promise<PlantStage> {
  const { data } = await http.post<{ stage: PlantStage }>(
    `/admin/plants/${plantId}/stages`,
    body
  )
  return data.stage
}

export type StageInput = {
  name?: string
  sunlightRequired?: number
}

export async function updateStage(
  id: string,
  body: StageInput
): Promise<PlantStage> {
  const { data } = await http.patch<{ stage: PlantStage }>(
    `/admin/plant-stages/${id}`,
    body
  )
  return data.stage
}

export async function deleteStage(id: string): Promise<void> {
  await http.delete(`/admin/plant-stages/${id}`)
}

export async function reorderStages(
  plantId: string,
  ids: string[]
): Promise<void> {
  await http.post(`/admin/plants/${plantId}/stages/reorder`, { ids })
}

export async function uploadStageAsset(
  stageId: string,
  kind: StageAssetKind,
  file: File,
  onProgress?: (percent: number) => void
): Promise<PlantStage> {
  const form = new FormData()
  form.append('file', file)
  const { data } = await http.post<{ stage: PlantStage }>(
    `/admin/plant-stages/${stageId}/assets/${kind}`,
    form,
    uploadConfig(onProgress)
  )
  return data.stage
}

export async function deleteStageAsset(
  stageId: string,
  kind: StageAssetKind
): Promise<PlantStage> {
  const { data } = await http.delete<{ stage: PlantStage }>(
    `/admin/plant-stages/${stageId}/assets/${kind}`
  )
  return data.stage
}

// ---- Lyrics ----
export async function listLyrics(trackId: string): Promise<Lyrics[]> {
  const { data } = await http.get<{ lyrics: Lyrics[] }>(
    `/admin/tracks/${trackId}/lyrics`
  )
  return data.lyrics
}

export async function upsertLyrics(
  trackId: string,
  languageCode: string,
  content: string
): Promise<Lyrics> {
  const { data } = await http.put<{ lyrics: Lyrics }>(
    `/admin/tracks/${trackId}/lyrics`,
    { languageCode, content }
  )
  return data.lyrics
}

export async function deleteLyrics(
  trackId: string,
  lang: string
): Promise<void> {
  await http.delete(`/admin/tracks/${trackId}/lyrics/${lang}`)
}

// ---- Remote config ----
export type RemoteConfigState = {
  config: RemoteConfig
  // Whether the API can send email (reset codes). Absent on an older API.
  emailConfigured: boolean
}

export async function getRemoteConfig(): Promise<RemoteConfigState> {
  const { data } = await http.get<{ config: RemoteConfig; emailConfigured?: boolean }>(
    '/admin/remote-config'
  )
  return { config: data.config, emailConfigured: data.emailConfigured ?? false }
}

// Each panel saves only its own switch; the API keeps the rest as they are.
export type RemoteConfigInput = Partial<{
  onboardingPaywall: boolean
  passwordReset: boolean
  inviteHearts: boolean
}>

export async function updateRemoteConfig(
  body: RemoteConfigInput
): Promise<RemoteConfig> {
  const { data } = await http.put<{ config: RemoteConfig }>(
    '/admin/remote-config',
    body
  )
  return data.config
}

// ---- Global Pause ----
export async function getPauseConfig(): Promise<PauseConfig> {
  const { data } = await http.get<{ config: PauseConfig }>(
    '/admin/pause/config'
  )
  return data.config
}

export type PauseConfigInput = {
  timezone: string
  lobbyAudioPath: string
  meditationAudioPath: string
  // Each is only used when its path is an external URL the server can't
  // measure; for an uploaded /media/... file the measured length wins.
  lobbyDurationSeconds: number
  meditationDurationSeconds: number
}

export async function updatePauseConfig(
  body: PauseConfigInput
): Promise<PauseConfig> {
  const { data } = await http.put<{ config: PauseConfig }>(
    '/admin/pause/config',
    body
  )
  return data.config
}

// ---- Pause session times ----
export type PauseSlotInput = {
  lobbyStart: string
  welcomeStart: string
  meditationStart: string
  windowEnd: string
}

export async function listPauseSlots(): Promise<PauseSlot[]> {
  const { data } = await http.get<{ slots: PauseSlot[] }>('/admin/pause/slots')
  return data.slots
}

export async function createPauseSlot(body: PauseSlotInput): Promise<PauseSlot> {
  const { data } = await http.post<{ slot: PauseSlot }>(
    '/admin/pause/slots',
    body
  )
  return data.slot
}

export async function updatePauseSlot(
  id: string,
  body: Partial<PauseSlotInput>
): Promise<PauseSlot> {
  const { data } = await http.patch<{ slot: PauseSlot }>(
    `/admin/pause/slots/${id}`,
    body
  )
  return data.slot
}

export async function deletePauseSlot(id: string): Promise<void> {
  await http.delete(`/admin/pause/slots/${id}`)
}

// ---- Pause welcome messages ----
export async function listPauseWelcomeMessages(): Promise<
  PauseWelcomeMessage[]
> {
  const { data } = await http.get<{ messages: PauseWelcomeMessage[] }>(
    '/admin/pause/welcome-messages'
  )
  return data.messages
}

export async function createPauseWelcomeMessage(body: {
  text: string
  displayOrder?: number
  isActive?: boolean
}): Promise<PauseWelcomeMessage> {
  const { data } = await http.post<{ message: PauseWelcomeMessage }>(
    '/admin/pause/welcome-messages',
    body
  )
  return data.message
}

export type PauseWelcomeMessageInput = {
  text?: string
  displayOrder?: number
  isActive?: boolean
}

export async function updatePauseWelcomeMessage(
  id: string,
  body: PauseWelcomeMessageInput
): Promise<PauseWelcomeMessage> {
  const { data } = await http.patch<{ message: PauseWelcomeMessage }>(
    `/admin/pause/welcome-messages/${id}`,
    body
  )
  return data.message
}

export async function deletePauseWelcomeMessage(id: string): Promise<void> {
  await http.delete(`/admin/pause/welcome-messages/${id}`)
}

export async function reorderPauseWelcomeMessages(
  ids: string[]
): Promise<void> {
  await http.post('/admin/pause/welcome-messages/reorder', { ids })
}

// ---- Pause intentions ----
export async function listPauseIntentions(): Promise<PauseIntentionOption[]> {
  const { data } = await http.get<{ intentions: PauseIntentionOption[] }>(
    '/admin/pause/intentions'
  )
  return data.intentions
}

export async function createPauseIntention(body: {
  key: string
  label: string
  displayOrder?: number
  isActive?: boolean
}): Promise<PauseIntentionOption> {
  const { data } = await http.post<{ intention: PauseIntentionOption }>(
    '/admin/pause/intentions',
    body
  )
  return data.intention
}

export type PauseIntentionInput = {
  key?: string
  label?: string
  displayOrder?: number
  isActive?: boolean
}

export async function updatePauseIntention(
  id: string,
  body: PauseIntentionInput
): Promise<PauseIntentionOption> {
  const { data } = await http.patch<{ intention: PauseIntentionOption }>(
    `/admin/pause/intentions/${id}`,
    body
  )
  return data.intention
}

export async function deletePauseIntention(id: string): Promise<void> {
  await http.delete(`/admin/pause/intentions/${id}`)
}

export async function reorderPauseIntentions(ids: string[]): Promise<void> {
  await http.post('/admin/pause/intentions/reorder', { ids })
}

// ---- Peace messages ----
export async function listPeaceMessages(params?: {
  status?: PeaceMessageStatus
  pauseDate?: string
  // Reported messages only, most-reported first.
  reported?: boolean
}): Promise<AdminPeaceMessage[]> {
  const { data } = await http.get<{ messages: AdminPeaceMessage[] }>(
    '/admin/pause/messages',
    { params }
  )
  return data.messages
}

// Messages with reports no admin has decided on yet: the sidebar badge.
export async function getPeaceMessageReviewCount(): Promise<number> {
  const { data } = await http.get<{ count: number }>(
    '/admin/pause/messages/review-count'
  )
  return data.count
}

export async function updatePeaceMessageStatus(
  id: string,
  status: PeaceMessageStatus
): Promise<AdminPeaceMessage> {
  const { data } = await http.patch<{ message: AdminPeaceMessage }>(
    `/admin/pause/messages/${id}`,
    { status }
  )
  return data.message
}

// ---- Pause stats ----
export async function getPauseStats(days = 7): Promise<PauseStats> {
  const { data } = await http.get<PauseStats>('/admin/pause/stats', {
    params: { days },
  })
  return data
}

// ---- Pending changes (safe publish) ----
//
// Content edits stage rather than apply, so these four calls are what actually
// move content. `refs` are the "ENTITY:id" keys carried on each PendingChange.

export async function listPendingChanges(): Promise<PendingChange[]> {
  const { data } = await http.get<{ changes: PendingChange[]; count: number }>(
    '/admin/changes'
  )
  return data.changes
}

/** Cheap enough for the nav badge to refetch after every mutation. */
export async function getPendingCount(): Promise<number> {
  const { data } = await http.get<{ count: number }>('/admin/changes/count')
  return data.count
}

type Selection = { refs: string[] } | { all: true }

/** Dry run: blockers, warnings, and any changes pulled in as dependencies. */
export async function validateChanges(
  selection: Selection
): Promise<ValidationReport> {
  const { data } = await http.post<ValidationReport>(
    '/admin/changes/validate',
    selection
  )
  return data
}

export async function publishChanges(
  selection: Selection
): Promise<PublishResult> {
  const { data } = await http.post<PublishResult>(
    '/admin/changes/publish',
    selection
  )
  return data
}

export async function discardChanges(
  selection: Selection
): Promise<DiscardResult> {
  const { data } = await http.post<DiscardResult>(
    '/admin/changes/discard',
    selection
  )
  return data
}
