import { useEffect, type MouseEvent } from 'react'
import { StoreBadges } from '../landing/components/StoreBadges.tsx'
import { Atmosphere, LogoMark, Wordmark } from '../landing/components/shared.tsx'
import { currentPlatform } from '../platform.ts'
import { displayCode } from '../shortCode.ts'
import { appStoreURL, playStoreURL } from '../stores.ts'
import { inviteCopy } from './copy.ts'
import { InviteArt } from './InviteArt.tsx'
import { inviteURL, parseInvite, playStoreInviteURL } from './invite.ts'
import './invite.css'

const copyTimeoutMs = 800

/** Settles either way: a refused or stalled copy must not keep anyone from the store. */
async function tryCopy(text: string) {
  try {
    await Promise.race([
      navigator.clipboard.writeText(text),
      new Promise((resolve) => setTimeout(resolve, copyTimeoutMs)),
    ])
  } catch {
    // The code on the page is the way back in.
  }
}

export default function InvitePage() {
  const copy = inviteCopy(navigator.language)
  const platform = currentPlatform()
  const { kind, code } = parseInvite(location.pathname)
  const { headline, line } = copy.pages[kind]

  useEffect(() => {
    document.documentElement.lang = copy.lang
  }, [copy.lang])

  // The App Store passes nothing on to the app, so on iOS the invite travels by clipboard.
  const copyThenOpenStore = async (event: MouseEvent, code: string) => {
    event.preventDefault()
    await tryCopy(inviteURL(kind, code))
    location.href = appStoreURL
  }

  return (
    <main className="invite">
      <Atmosphere />
      <a className="invite-logo" href="/" aria-label="DEEP">
        <LogoMark size={26} />
        <Wordmark />
      </a>
      <div className="invite-body">
        <InviteArt kind={kind} />
        <h1>{headline}</h1>
        <p className="invite-line">{line}</p>
        {platform === 'ios' && (
          <a className="pill" href={appStoreURL} onClick={code ? (event) => copyThenOpenStore(event, code) : undefined}>
            {copy.get}
          </a>
        )}
        {platform === 'android' && (
          <a className="pill" href={code ? playStoreInviteURL(code) : playStoreURL}>
            {copy.get}
          </a>
        )}
        {platform === 'other' && <StoreBadges balanced />}
        {code && (
          <div className="invite-code">
            <p>{copy.note[platform]}</p>
            <p>{copy.codeLabel}</p>
            <strong>{displayCode(code)}</strong>
          </div>
        )}
      </div>
    </main>
  )
}
