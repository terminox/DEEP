import { useState, type FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { getRemoteConfig, updateRemoteConfig } from '../api/endpoints'
import { apiErrorMessage } from '../api/errors'
import { PendingBar } from '../components/PendingBar'

type ConfigForm = {
  onboardingPaywall: boolean
}

function OnboardingPanel() {
  const qc = useQueryClient()
  const { data, isLoading, error } = useQuery({
    queryKey: ['remote-config'],
    queryFn: () => getRemoteConfig(),
  })

  // `edits` holds only what the admin has touched; the fetched config fills
  // in the rest, so no effect is needed to seed the form.
  const [edits, setEdits] = useState<Partial<ConfigForm>>({})
  const [formError, setFormError] = useState<string | null>(null)
  const [saved, setSaved] = useState(false)

  const form: ConfigForm | null = data
    ? { onboardingPaywall: data.onboardingPaywall, ...edits }
    : null

  const save = useMutation({
    mutationFn: (body: ConfigForm) => updateRemoteConfig(body),
    onSuccess: () => {
      setEdits({})
      setFormError(null)
      setSaved(true)
      qc.invalidateQueries({ queryKey: ['remote-config'] })
    },
    onError: (e) => {
      setSaved(false)
      setFormError(apiErrorMessage(e))
    },
  })

  const update = (patch: Partial<ConfigForm>) => {
    setSaved(false)
    setEdits((prev) => ({ ...prev, ...patch }))
  }

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    if (form) save.mutate(form)
  }

  return (
    <div className="panel">
      <div className="panel-title">Onboarding</div>
      {error && <div className="error-banner">{apiErrorMessage(error)}</div>}
      {formError && <div className="error-banner">{formError}</div>}
      {saved && (
        <div className="success-banner">
          Saved as a pending change. The apps keep the current behaviour until
          you publish it.
        </div>
      )}
      <PendingBar entityKey="REMOTE_CONFIG:1" />
      {isLoading || !form ? (
        <div className="state">Loading…</div>
      ) : (
        <form onSubmit={handleSubmit}>
          <div className="field checkbox-field">
            <input
              id="onboardingPaywall"
              type="checkbox"
              checked={form.onboardingPaywall}
              onChange={(e) => update({ onboardingPaywall: e.target.checked })}
            />
            <label htmlFor="onboardingPaywall">
              Show the DEEP Premium paywall during onboarding
            </label>
          </div>
          <div className="field-hint">
            Off by default. When on, new members see the paywall right after
            they create an account. Either way, the paywall opens whenever
            someone taps a premium sound or plant. Applies to DEEP on iOS and
            Android from the next onboarding that starts; app versions released
            before this switch existed always show the paywall.
          </div>
          <div className="form-actions">
            <button className="btn" type="submit" disabled={save.isPending}>
              Save
            </button>
          </div>
        </form>
      )}
    </div>
  )
}

function RemoteConfigPage() {
  return (
    <div>
      <div className="page-header">
        <div>
          <h1>Remote config</h1>
          <div className="page-subtitle">
            Switches that change how the apps behave without a new release.
            They reach every user at once, so they publish explicitly.
          </div>
        </div>
      </div>

      <div className="stack">
        <OnboardingPanel />
      </div>
    </div>
  )
}

export default RemoteConfigPage
