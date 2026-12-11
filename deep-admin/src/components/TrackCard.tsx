import { useState } from 'react'
import { useMutation } from '@tanstack/react-query'
import { updateTrack, uploadTrackAudio } from '../api/endpoints'
import type { AccessTier, SoundTeacher, Track, TrackKind } from '../api/types'
import { ACCESS_TIER_LABELS, TRACK_KINDS } from '../api/types'
import { apiErrorMessage } from '../api/errors'
import { AccessTierField } from './AccessTier'
import { formatDuration } from '../lib/media'
import { LyricsEditor } from './LyricsEditor'
import { MediaDropzone } from './MediaDropzone'
import { PendingBadge } from './PendingBadge'

type Props = {
  track: Track
  teachers: SoundTeacher[]
  index: number
  count: number
  onMove: (dir: -1 | 1) => void
  onDelete: () => void
  onChanged: () => void
}

export function TrackCard({ track, teachers, index, count, onMove, onDelete, onChanged }: Props) {
  const [editing, setEditing] = useState(false)
  const [showLyrics, setShowLyrics] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const [title, setTitle] = useState(track.title)
  const [duration, setDuration] = useState(String(track.durationSeconds))
  const [kind, setKind] = useState<TrackKind>(track.kind)
  const [accessTier, setAccessTier] = useState<AccessTier>(track.accessTier)

  // Hiding a track pulls it off the app without deleting it - and, like every
  // other content edit here, only takes effect when published.
  const toggleVisible = useMutation({
    mutationFn: () => updateTrack(track.id, { isActive: !track.isActive }),
    onSuccess: () => {
      setError(null)
      onChanged()
    },
    onError: (e) => setError(apiErrorMessage(e)),
  })

  const setTeacher = useMutation({
    mutationFn: (teacherId: string | null) => updateTrack(track.id, { teacherId }),
    onSuccess: () => {
      setError(null)
      onChanged()
    },
    onError: (e) => setError(apiErrorMessage(e)),
  })

  // A teacher staged for deletion can't take new picks, but stays listed when
  // this track already has them so the select never shows a blank value.
  const teacherOptions = teachers.filter(
    (t) => t.pending?.op !== 'DELETE' || t.id === track.teacherId,
  )

  const save = useMutation({
    mutationFn: () =>
      updateTrack(track.id, {
        title,
        durationSeconds: Number(duration),
        kind,
        accessTier,
      }),
    onSuccess: () => {
      setEditing(false)
      setError(null)
      onChanged()
    },
    onError: (e) => setError(apiErrorMessage(e)),
  })

  return (
    <div className="panel">
      {error && <div className="error-banner">{error}</div>}

      {editing ? (
        <div>
          <div className="form-row">
            <div className="field">
              <label>Title</label>
              <input value={title} onChange={(e) => setTitle(e.target.value)} />
            </div>
            <div className="field">
              <label>Duration (seconds)</label>
              <input
                type="number"
                min={1}
                value={duration}
                onChange={(e) => setDuration(e.target.value)}
              />
            </div>
          </div>
          <div className="form-row">
            <div className="field">
              <label>Kind</label>
              <select value={kind} onChange={(e) => setKind(e.target.value as TrackKind)}>
                {TRACK_KINDS.map((k) => (
                  <option key={k} value={k}>
                    {k}
                  </option>
                ))}
              </select>
            </div>
            <AccessTierField value={accessTier} onChange={setAccessTier} />
          </div>
          <div className="form-actions">
            <button className="btn" onClick={() => save.mutate()} disabled={save.isPending}>
              Save
            </button>
            <button
              className="btn btn-ghost"
              onClick={() => {
                setEditing(false)
                setTitle(track.title)
                setDuration(String(track.durationSeconds))
                setKind(track.kind)
                setAccessTier(track.accessTier)
                setError(null)
              }}
            >
              Cancel
            </button>
          </div>
        </div>
      ) : (
        <div className="row-between">
          <div>
            <div className="title-cell-row">
              <div className="title-cell" style={{ fontSize: 16 }}>
                {track.title}
              </div>
              {!track.isActive && <span className="badge">Hidden</span>}
              <PendingBadge pending={track.pending} />
            </div>
            <div className="subtitle-cell">
              {formatDuration(track.durationSeconds)} · {track.kind}
              {track.accessTier !== 'FREE' && `  · ${ACCESS_TIER_LABELS[track.accessTier]}`}
              {track.lyricsLanguages.length > 0 &&
                `  · Lyrics: ${track.lyricsLanguages.join(', ')}`}
            </div>
          </div>
          <div className="row-actions">
            <button
              className="btn btn-ghost btn-icon"
              disabled={index === 0}
              onClick={() => onMove(-1)}
              title="Move up"
            >
              ↑
            </button>
            <button
              className="btn btn-ghost btn-icon"
              disabled={index === count - 1}
              onClick={() => onMove(1)}
              title="Move down"
            >
              ↓
            </button>
            <button className="btn btn-ghost btn-sm" onClick={() => setEditing(true)}>
              Edit
            </button>
            <button
              className={`btn btn-sm ${track.isActive ? 'btn-ghost' : ''}`}
              onClick={() => toggleVisible.mutate()}
              disabled={toggleVisible.isPending}
            >
              {track.isActive ? 'Hide' : 'Show'}
            </button>
            <button className="btn btn-danger btn-sm" onClick={onDelete}>
              Delete
            </button>
          </div>
        </div>
      )}

      {!editing && (
        <div style={{ marginTop: 16, borderTop: '1px solid var(--border)', paddingTop: 16 }}>
          <MediaDropzone
            label="Audio"
            kind="audio"
            currentUrl={track.audioUrl}
            onUpload={async (file, onProgress) => {
              await uploadTrackAudio(track.id, file, onProgress)
              onChanged()
            }}
            onDurationDetected={(seconds) => setDuration(String(Math.round(seconds)))}
          />

          <div className="field" style={{ marginTop: 16 }}>
            <label>Teacher</label>
            <select
              value={track.teacherId ?? ''}
              onChange={(e) => setTeacher.mutate(e.target.value || null)}
              disabled={setTeacher.isPending}
            >
              <option value="">None</option>
              {/* A teacher discarded or deleted while this track still names
                  them: say so, or the select reads "None" and picking None
                  again changes nothing. */}
              {track.teacherId && !teachers.some((t) => t.id === track.teacherId) && (
                <option value={track.teacherId} disabled>
                  (removed teacher)
                </option>
              )}
              {teacherOptions.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.name}
                </option>
              ))}
            </select>
          </div>

          <div style={{ marginTop: 16 }}>
            <button className="btn btn-ghost btn-sm" onClick={() => setShowLyrics((v) => !v)}>
              {showLyrics ? 'Hide lyrics' : 'Edit lyrics'}
            </button>
          </div>
          {showLyrics && <LyricsEditor trackId={track.id} onChanged={onChanged} />}
        </div>
      )}
    </div>
  )
}
