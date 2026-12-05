import type { AccessTier } from '../api/types'
import { ACCESS_TIERS, ACCESS_TIER_LABELS } from '../api/types'

type FieldProps = {
  value: AccessTier
  onChange: (tier: AccessTier) => void
}

/** Who may open a piece of content: Free, Supporter or Premium. */
export function AccessTierField({ value, onChange }: FieldProps) {
  return (
    <div className="field">
      <label>Access</label>
      <select value={value} onChange={(e) => onChange(e.target.value as AccessTier)}>
        {ACCESS_TIERS.map((t) => (
          <option key={t} value={t}>
            {ACCESS_TIER_LABELS[t]}
          </option>
        ))}
      </select>
    </div>
  )
}

/** The Supporter / Premium badge. Free content gets none. */
export function AccessBadge({ tier }: { tier: AccessTier }) {
  if (tier === 'FREE') return null
  return <span className="badge badge-premium">{ACCESS_TIER_LABELS[tier]}</span>
}
