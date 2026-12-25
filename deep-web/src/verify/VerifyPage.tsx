// The page a reviewer lands on after scanning the QR code on a Growth Passport PDF.
import { useEffect, useState, type ReactNode } from 'react'
import { LogoMark, Wordmark } from '../landing/components/shared.tsx'
import { languageNames, languages, site, type Language } from '../legal/document.ts'
import '../legal/legal.css'
import { normalizeCode } from '../shortCode.ts'
import { copy, type Copy } from './copy.ts'
import { formatCount, formatDay, formatIssued } from './format.ts'
import { parseIssue, type Issue, type PassportRecord } from './record.ts'
import './verify.css'

const apiBase = (import.meta.env.VITE_API_BASE_URL || 'https://deep-api-696592457470.asia-southeast1.run.app').replace(
  /\/+$/,
  '',
)

type View =
  | { kind: 'loading' }
  | { kind: 'verified'; issue: Issue }
  | { kind: 'notFound' }
  | { kind: 'unreachable' }

const initialLanguage = (): Language => {
  const asked = new URLSearchParams(window.location.search).get('lang')
  if (asked === 'th' || asked === 'en') return asked
  return navigator.language.toLowerCase().startsWith('th') ? 'th' : 'en'
}

/** The last path segment of /verify/<code>, else ?code=. Null when the URL carries no code. */
const codeFromLocation = (): string | null => {
  const last = window.location.pathname.split('/').filter(Boolean).at(-1)
  const fromPath = last && last !== 'verify' && last !== 'index.html' ? last : null
  const raw = fromPath ?? new URLSearchParams(window.location.search).get('code')
  if (!raw) return null
  try {
    return decodeURIComponent(raw).trim() || null
  } catch {
    return raw.trim() || null
  }
}

const requestTimeoutMs = 15_000
const passportCodeLength = 12

async function fetchView(code: string, language: Language, signal: AbortSignal): Promise<View> {
  try {
    const response = await fetch(`${apiBase}/passport/verify/${encodeURIComponent(code)}`, {
      headers: { Accept: 'application/json', 'Accept-Language': language },
      credentials: 'omit',
      cache: 'no-store',
      referrerPolicy: 'no-referrer',
      signal: AbortSignal.any([signal, AbortSignal.timeout(requestTimeoutMs)]),
    })
    if (response.status === 404) return { kind: 'notFound' }
    const body: unknown = await response.json().catch(() => null)
    if (!response.ok) return { kind: 'unreachable' }
    const issue = parseIssue(body)
    return issue ? { kind: 'verified', issue } : { kind: 'unreachable' }
  } catch {
    return { kind: 'unreachable' }
  }
}

export default function VerifyPage() {
  const [language, setLanguage] = useState(initialLanguage)
  const [raw] = useState(codeFromLocation)
  const code = raw === null ? null : normalizeCode(raw, passportCodeLength)
  const [attempt, setAttempt] = useState(0)
  const [view, setView] = useState<View>({ kind: 'loading' })
  const text = copy[language]

  useEffect(() => {
    document.documentElement.lang = language
    document.title = `${text.title} | DEEP`
  }, [language, text.title])

  useEffect(() => {
    if (code === null) return
    const controller = new AbortController()
    setView({ kind: 'loading' })
    fetchView(code, language, controller.signal).then((next) => {
      if (!controller.signal.aborted) setView(next)
    })
    return () => controller.abort()
  }, [code, attempt])

  return (
    <div className="verify">
      <header className="legal-top">
        <a className="legal-home" href="/" aria-label="DEEP">
          <LogoMark size={26} />
          <Wordmark className="legal-wordmark" />
        </a>
        <nav className="legal-languages" aria-label={language === 'th' ? 'ภาษา' : 'Language'}>
          {languages.map((option) => (
            <button
              key={option}
              type="button"
              lang={option}
              aria-pressed={option === language}
              onClick={() => setLanguage(option)}
            >
              {languageNames[option]}
            </button>
          ))}
        </nav>
      </header>

      <main className="verify-body" aria-live="polite">
        {raw === null ? (
          <Message title={text.noCodeTitle} body={text.noCodeBody} />
        ) : code === null ? (
          <Message title={text.notFoundTitle} body={text.notFoundBody} tone="alert" />
        ) : view.kind === 'loading' ? (
          <p className="verify-loading">{text.loading}</p>
        ) : view.kind === 'notFound' ? (
          <Message title={text.notFoundTitle} body={text.notFoundBody} tone="alert" />
        ) : view.kind === 'unreachable' ? (
          <Message
            title={text.unreachableTitle}
            body={text.unreachableBody}
            tone="alert"
            action={
              <button type="button" className="pill pill--ghost" onClick={() => setAttempt((n) => n + 1)}>
                {text.retry}
              </button>
            }
          />
        ) : (
          <Passport issue={view.issue} language={language} text={text} />
        )}
      </main>

      <footer className="legal-foot">
        <a href="/privacy">Privacy</a>
        <a href="/terms">Terms</a>
        <a href={`mailto:${site.supportEmail}`}>{language === 'th' ? 'ติดต่อ' : 'Contact'}</a>
      </footer>
    </div>
  )
}

function Message({
  title,
  body,
  tone,
  action,
}: {
  title: string
  body: string
  tone?: 'alert'
  action?: ReactNode
}) {
  return (
    <section className="verify-card verify-message frosted" data-tone={tone}>
      <h1>{title}</h1>
      <p>{body}</p>
      {action}
    </section>
  )
}

function Fact({ value, label }: { value: string; label: string }) {
  return (
    <div className="verify-fact">
      <dt>{label}</dt>
      <dd>{value}</dd>
    </div>
  )
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="verify-card frosted">
      <h2>{title}</h2>
      {children}
    </section>
  )
}

function Passport({ issue, language, text }: { issue: Issue; language: Language; text: Copy }) {
  const { passport: record } = issue
  const day = (value: string) => formatDay(value, language)
  const number = (value: number) => formatCount(value, language)
  const { practice, pause, peaceMessages } = record
  const causes = record.compassion.filter((cause) => cause.hearts > 0)
  const hasPractice = practice.sessions > 0 || practice.minutes > 0 || practice.practiceDays > 0

  return (
    <>
      <section className="verify-card verify-seal frosted" data-tone="verified">
        <p className="verify-badge">
          <span aria-hidden="true" className="verify-tick" />
          <span>{text.verified}</span>
        </p>
        <h1>{text.verifiedLead}</h1>
        <dl className="verify-facts">
          <Fact value={issue.displayCode} label={text.passportNumber} />
          <Fact value={formatIssued(issue.issuedAt, record.timezone, language)} label={text.issued} />
        </dl>
      </section>

      <Section title={text.holder}>
        <p className="verify-name">{record.holder.name}</p>
        <p className="verify-note">{text.givenByMember}</p>
        <dl className="verify-facts">
          <Fact value={day(record.holder.memberSince)} label={text.memberSince} />
        </dl>
      </Section>

      {record.plants.length > 0 && (
        <Section title={text.garden}>
          <div className="verify-plants">
            {record.plants.map((plant, index) => (
              <article className="verify-plant" key={index}>
                <header>
                  <h3>{plant.name}</h3>
                  {plant.tagline && <p>{plant.tagline}</p>}
                </header>
                <dl className="verify-facts">
                  <Fact value={number(plant.sunlight)} label={text.sunlight} />
                </dl>
                <ol className="verify-stages">
                  {plant.stages.map((stage, stageIndex) => (
                    <li key={stageIndex} data-reached={stage.reached}>
                      <span className="verify-stage-name">{stage.name}</span>
                      <span className="verify-stage-date">
                        {!stage.reached
                          ? text.stageAhead
                          : stage.reachedOn
                            ? text.reachedOn(day(stage.reachedOn))
                            : text.reached}
                      </span>
                    </li>
                  ))}
                </ol>
              </article>
            ))}
          </div>
        </Section>
      )}

      {hasPractice && (
        <Section title={text.practice}>
          <dl className="verify-facts">
            <Fact value={number(practice.sessions)} label={text.sessions} />
            <Fact value={number(practice.minutes)} label={text.minutes} />
            <Fact value={number(practice.practiceDays)} label={text.practiceDays} />
            {practice.firstSessionOn && <Fact value={day(practice.firstSessionOn)} label={text.firstSession} />}
          </dl>
        </Section>
      )}

      {pause.attended > 0 && (
        <Section title={text.pause}>
          <dl className="verify-facts">
            <Fact value={number(pause.attended)} label={text.nightsAttended} />
            {pause.firstOn && <Fact value={day(pause.firstOn)} label={text.firstAttended} />}
          </dl>
        </Section>
      )}

      {causes.length > 0 && (
        <Section title={text.hearts}>
          <ul className="verify-causes">
            {causes.map((cause, index) => (
              <li key={index}>
                <span className="verify-cause-name">{cause.label}</span>
                <span className="verify-cause-hearts">
                  {number(cause.hearts)} {text.heartsUnit}
                </span>
                {cause.firstGivenOn && <span className="verify-cause-date">{text.firstGiven(day(cause.firstGivenOn))}</span>}
              </li>
            ))}
          </ul>
        </Section>
      )}

      {peaceMessages.count > 0 && (
        <Section title={text.messages}>
          <dl className="verify-facts">
            <Fact value={number(peaceMessages.count)} label={text.messagesShared} />
            {peaceMessages.firstOn && <Fact value={day(peaceMessages.firstOn)} label={text.firstShared} />}
          </dl>
        </Section>
      )}

      {isEmpty(record) && <p className="verify-note verify-empty">{text.nothingRecorded}</p>}

      <p className="verify-provenance">{text.provenance}</p>
    </>
  )
}

const isEmpty = (record: PassportRecord): boolean =>
  record.plants.length === 0 &&
  record.practice.sessions === 0 &&
  record.practice.minutes === 0 &&
  record.practice.practiceDays === 0 &&
  record.pause.attended === 0 &&
  record.compassion.every((cause) => cause.hearts === 0) &&
  record.peaceMessages.count === 0
