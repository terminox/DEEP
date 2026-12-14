import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import '../tokens.css'
import '../landing/components/shared.css'
import LoungePage from './LoungePage.tsx'
import { redirectToStore } from './redirect.ts'

// In-app browsers can ignore the redirect; the page below is the fallback for them and desktops.
if (!redirectToStore()) {
  createRoot(document.getElementById('root')!).render(
    <StrictMode>
      <LoungePage />
    </StrictMode>,
  )
}
