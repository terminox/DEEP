import { useState, type FormEvent, type ReactNode } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { getRemoteConfig, updateRemoteConfig } from '../api/endpoints'
import { apiErrorMessage } from '../api/errors'
import { PendingBar } from '../components/PendingBar'

type SwitchField = 'onboardingPaywall' | 'passwordReset' | 'inviteHearts'

type SwitchPanelProps = {
  title: string
  field: SwitchField
  label: string
  hint: ReactNode
  // Shown above the form while the switch would not work if turned on.
  warning?: (emailConfigured: boolean) => ReactNode
}

// One switch with its own Save, so saving one panel never re-stages another.
function SwitchPanel({ title, field, label, hint, warning }: SwitchPanelProps) {
  const qc = useQueryClient()
  const { data, isLoading, error } = useQuery({
    queryKey: ['remote-config'],
    queryFn: () => getRemoteConfig(),
  })

  // `edit` holds the value only once the admin has touched it; the fetched
  // config fills in the rest, so no effect is needed to seed the form.
  const [edit, setEdit] = useState<boolean | null>(null)
  const [formError, setFormError] = useState<string | null>(null)
  const [saved, setSaved] = useState(false)

  const value = data ? (edit ?? data.config[field]) : null

  const save = useMutation({
    mutationFn: (next: boolean) => updateRemoteConfig({ [field]: next }),
    onSuccess: () => {
      setEdit(null)
      setFormError(null)
      setSaved(true)
      qc.invalidateQueries({ queryKey: ['remote-config'] })
    },
    onError: (e) => {
      setSaved(false)
      setFormError(apiErrorMessage(e))
    },
  })

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    if (value !== null) save.mutate(value)
  }

  const warningContent = data && warning ? warning(data.emailConfigured) : null

  return (
    <div className="panel">
      <div className="panel-title">{title}</div>
      {error && <div className="error-banner">{apiErrorMessage(error)}</div>}
      {formError && <div className="error-banner">{formError}</div>}
      {warningContent && <div className="warning-banner">{warningContent}</div>}
      {saved && (
        <div className="success-banner">
          Saved as a pending change. The apps keep the current behaviour until
          you publish it.
        </div>
      )}
      <PendingBar entityKey="REMOTE_CONFIG:1" />
      {isLoading || value === null ? (
        <div className="state">Loading…</div>
      ) : (
        <form onSubmit={handleSubmit}>
          <div className="field checkbox-field">
            <input
              id={field}
              type="checkbox"
              checked={value}
              onChange={(e) => {
                setSaved(false)
                setEdit(e.target.checked)
              }}
            />
            <label htmlFor={field}>{label}</label>
          </div>
          <div className="field-hint">{hint}</div>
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
        <SwitchPanel
          title="Onboarding"
          field="onboardingPaywall"
          label="Show the DEEP Premium paywall during onboarding"
          hint={
            <>
              Off by default. When on, new members see the paywall right after
              they create an account. Either way, the paywall opens whenever
              someone taps a premium sound or plant. Applies to DEEP on iOS and
              Android from the next onboarding that starts; app versions
              released before this switch existed always show the paywall.
            </>
          }
        />
        <SwitchPanel
          title="Account"
          field="passwordReset"
          label="Let members reset a forgotten password by email"
          hint={
            <>
              Off by default. When on, the log in screen shows “Forgot
              password?”, which emails a six-digit code. Applies to DEEP 1.2.0
              and later on iOS and Android, from the next time someone opens
              log in.
            </>
          }
          warning={(emailConfigured) =>
            emailConfigured ? null : (
              <>
                Email isn’t set up on the server yet, so no code can be sent.
                Keep this off until it is: members would see “can’t send the
                code right now”.
              </>
            )
          }
        />
        <SwitchPanel
          title="Invites"
          field="inviteHearts"
          label="Hearts for invites"
          hint={
            <>
              On by default. When on, a new member and the friend who invited
              them each receive 5 hearts after the new member’s first practice.
              Turning it off affects friends who practise from then on. Takes
              effect after you publish it.
            </>
          }
        />
      </div>
    </div>
  )
}

export default RemoteConfigPage
