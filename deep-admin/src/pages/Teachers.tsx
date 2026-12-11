import { useState, type FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  createTeacher,
  deleteTeacher,
  listTeachers,
  updateTeacher,
  uploadMedia,
} from '../api/endpoints'
import type { SoundTeacher } from '../api/types'
import { apiErrorMessage } from '../api/errors'
import { resolveMediaUrl } from '../lib/media'
import { MediaDropzone } from '../components/MediaDropzone'
import { PendingBadge } from '../components/PendingBadge'

type FormState = {
  name: string
  bio: string
  imageUrl: string
}

const emptyForm: FormState = { name: '', bio: '', imageUrl: '' }

function excerpt(text: string, max = 120) {
  return text.length > max ? `${text.slice(0, max).trimEnd()}…` : text
}

function TeachersPage() {
  const qc = useQueryClient()
  const [editingId, setEditingId] = useState<string | null>(null)
  const [form, setForm] = useState<FormState>(emptyForm)
  const [formError, setFormError] = useState<string | null>(null)

  const { data, isLoading, error } = useQuery({
    queryKey: ['teachers'],
    queryFn: () => listTeachers(),
  })

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: ['teachers'] })
    qc.invalidateQueries({ queryKey: ['collection'] })
  }

  const reset = () => {
    setEditingId(null)
    setForm(emptyForm)
    setFormError(null)
  }

  const startEdit = (t: SoundTeacher) => {
    setEditingId(t.id)
    setFormError(null)
    setForm({ name: t.name, bio: t.bio ?? '', imageUrl: t.imageUrl ?? '' })
  }

  const save = useMutation({
    mutationFn: async () => {
      const payload = {
        name: form.name.trim(),
        bio: form.bio.trim() ? form.bio.trim() : null,
        imageUrl: form.imageUrl.trim() ? form.imageUrl.trim() : null,
      }
      if (editingId) {
        await updateTeacher(editingId, payload)
      } else {
        await createTeacher(payload)
      }
    },
    onSuccess: () => {
      reset()
      invalidate()
    },
    onError: (e) => setFormError(apiErrorMessage(e)),
  })

  const remove = useMutation({
    mutationFn: (id: string) => deleteTeacher(id),
    onSuccess: invalidate,
    onError: (e) => setFormError(apiErrorMessage(e)),
  })

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    save.mutate()
  }

  return (
    <div>
      <div className="page-header">
        <div>
          <h1>Teachers</h1>
          <div className="page-subtitle">
            People who guide DEEP Sound tracks, picked per track
          </div>
        </div>
      </div>

      <div className="panel">
        <div className="panel-title">{editingId ? 'Edit teacher' : 'New teacher'}</div>
        {formError && <div className="error-banner">{formError}</div>}
        <form onSubmit={handleSubmit}>
          <div className="field">
            <label>Name</label>
            <input
              value={form.name}
              onChange={(e) => setForm({ ...form, name: e.target.value })}
              required
            />
          </div>
          <div className="field">
            <label>Bio</label>
            <textarea
              rows={4}
              value={form.bio}
              onChange={(e) => setForm({ ...form, bio: e.target.value })}
            />
          </div>
          <MediaDropzone
            label="Portrait"
            kind="image"
            currentUrl={form.imageUrl || null}
            onUpload={async (file, onProgress) => {
              const media = await uploadMedia('image', file, onProgress)
              setForm((f) => ({ ...f, imageUrl: media.path }))
            }}
            onClear={() => setForm((f) => ({ ...f, imageUrl: '' }))}
            urlInput={{
              value: form.imageUrl,
              onChange: (v) => setForm((f) => ({ ...f, imageUrl: v })),
              placeholder: 'https://…',
            }}
          />
          <div className="form-actions">
            <button className="btn" type="submit" disabled={save.isPending}>
              {editingId ? 'Save changes' : 'Create teacher'}
            </button>
            {editingId && (
              <button type="button" className="btn btn-ghost" onClick={reset}>
                Cancel
              </button>
            )}
          </div>
        </form>
      </div>

      {error && <div className="error-banner">{apiErrorMessage(error)}</div>}

      {isLoading ? (
        <div className="state">Loading…</div>
      ) : (
        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                <th>Teacher</th>
                <th>Tracks</th>
                <th style={{ width: 200 }}>Actions</th>
              </tr>
            </thead>
            <tbody>
              {(data ?? []).map((t) => {
                const portrait = resolveMediaUrl(t.imageUrl)
                return (
                  <tr key={t.id}>
                    <td>
                      <div className="title-cell-row">
                        {portrait ? (
                          <img className="teacher-portrait" src={portrait} alt="" />
                        ) : (
                          <span className="teacher-portrait" />
                        )}
                        <div>
                          <div className="title-cell-row">
                            <span className="title-cell">{t.name}</span>
                            <PendingBadge pending={t.pending} />
                          </div>
                          {t.bio && <div className="subtitle-cell">{excerpt(t.bio)}</div>}
                        </div>
                      </div>
                    </td>
                    <td className="muted">
                      {t.trackCount} {t.trackCount === 1 ? 'track' : 'tracks'}
                    </td>
                    <td>
                      <div className="row-actions">
                        <button className="btn btn-ghost btn-sm" onClick={() => startEdit(t)}>
                          Edit
                        </button>
                        <button
                          className="btn btn-danger btn-sm"
                          disabled={remove.isPending}
                          onClick={() => {
                            if (
                              confirm(
                                `Stage deletion of teacher "${t.name}"?\n\nIts ${t.trackCount} track(s) stay in place with no teacher once you publish.`,
                              )
                            )
                              remove.mutate(t.id)
                          }}
                        >
                          Delete
                        </button>
                      </div>
                    </td>
                  </tr>
                )
              })}
              {data && data.length === 0 && (
                <tr>
                  <td colSpan={3} className="empty">
                    No teachers yet.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}

export default TeachersPage
