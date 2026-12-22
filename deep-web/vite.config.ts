import { resolve } from 'node:path'
import { defineConfig, type Plugin } from 'vite'
import react from '@vitejs/plugin-react'

// One page per URL: the app and Google Play link to these documents directly, so each is a real
// file at its own path rather than a client-side route that needs a rewrite to resolve.
const page = (path: string) => resolve(import.meta.dirname, path)

// The exceptions are /verify/<code> and /invite/<kind>/<code>: every code has its own URL, served by
// the same file. vercel.json does this in production; this mirrors it for `vite` and `vite preview`.
const codeRewrites: Plugin = {
  name: 'code-rewrites',
  configureServer: (server) => {
    server.middlewares.use(rewriteCodes)
  },
  configurePreviewServer: (server) => {
    server.middlewares.use(rewriteCodes)
  },
}

function rewriteCodes(
  req: { url?: string },
  _res: unknown,
  next: () => void,
) {
  const [path, query] = (req.url ?? '').split('?')
  if (/^\/verify(\/[^/]+)?$/.test(path) && path !== '/verify/index.html') {
    req.url = `/verify/index.html${query === undefined ? '' : `?${query}`}`
  }
  const invite = path.match(/^\/invite\/(session|garden|home)(\/|$)/)
  if (invite) {
    req.url = `/invite/${invite[1]}/index.html${query === undefined ? '' : `?${query}`}`
  }
  // Vercel serves /lounge from lounge/index.html; the dev and preview servers need the slash.
  if (path === '/lounge') {
    req.url = `/lounge/index.html${query === undefined ? '' : `?${query}`}`
  }
  next()
}

export default defineConfig({
  plugins: [react(), codeRewrites],
  build: {
    rollupOptions: {
      input: {
        main: page('index.html'),
        privacy: page('privacy/index.html'),
        terms: page('terms/index.html'),
        deleteAccount: page('delete-account/index.html'),
        verify: page('verify/index.html'),
        lounge: page('lounge/index.html'),
        inviteSession: page('invite/session/index.html'),
        inviteGarden: page('invite/garden/index.html'),
        inviteHome: page('invite/home/index.html'),
      },
    },
  },
})
