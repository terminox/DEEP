import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import '../tokens.css'
import '../landing/components/shared.css'
import InvitePage from './InvitePage.tsx'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <InvitePage />
  </StrictMode>,
)
