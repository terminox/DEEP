import { normalizeCode } from '../shortCode.ts'
import { playStoreURL } from '../stores.ts'

export type InviteKind = 'session' | 'garden' | 'home'

export type Invite = { kind: InviteKind; code: string | null }

const inviteCodeLength = 8

/** Reads /invite/<kind>/<code>. Anything that is not a code leaves a page without one. */
export function parseInvite(pathname: string): Invite {
  const [, , kind, code = ''] = pathname.split('/')
  return {
    kind: kind === 'session' || kind === 'garden' ? kind : 'home',
    code: normalizeCode(code, inviteCodeLength),
  }
}

export const inviteURL = (kind: InviteKind, code: string) => `https://deeppeace.space/invite/${kind}/${code}`

/** Google Play hands `referrer` to the app on its first launch. */
export const playStoreInviteURL = (code: string) =>
  `${playStoreURL}&referrer=${encodeURIComponent(`invite=${code}`)}`
