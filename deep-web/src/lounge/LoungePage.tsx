import { useEffect } from 'react'
import { StoreBadges } from '../landing/components/StoreBadges.tsx'
import { loungeCopy } from './copy.ts'
import './lounge.css'

export default function LoungePage() {
  const copy = loungeCopy(navigator.language)

  useEffect(() => {
    document.documentElement.lang = copy.lang
  }, [copy.lang])

  return (
    <main className="lounge">
      <img className="lounge-poster" src="/media/fuku-intro-poster.jpg" alt={copy.posterAlt} />
      <h1>{copy.headline}</h1>
      <p>{copy.line}</p>
      <StoreBadges balanced />
    </main>
  )
}
