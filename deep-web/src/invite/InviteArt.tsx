import type { InviteKind } from './invite.ts'

/** The session's halo ring and bead (BreathingOrb.swift), holding a different scene for each invite. */
export function InviteArt({ kind }: { kind: InviteKind }) {
  return (
    <div className={`invite-art invite-art--${kind}`} aria-hidden="true">
      <span className="invite-orb" />
      {kind === 'garden' && <img src="/media/invite-garden.webp" alt="" />}
      {kind === 'home' && <img src="/media/welcome-poster.jpg" alt="" />}
    </div>
  )
}
