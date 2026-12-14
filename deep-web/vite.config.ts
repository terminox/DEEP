import { resolve } from 'node:path'
import { defineConfig, type Plugin } from 'vite'
import react from '@vitejs/plugin-react'

// One page per URL: the app and Google Play link to these documents directly, so each is a real
// file at its own path rather than a client-side route that needs a rewrite to resolve.
const page = (path: string) => resolve(import.meta.dirname, path)

// The one exception is /verify/<code>: every passport has its own URL, served by the same file.
// vercel.json does this in production; this mirrors it for `vite` and `vite preview`.
const verifyRewrite: Plugin = {
  name: 'verify-rewrite',
  configureServer: (server) => {
    server.middlewares.use(rewriteVerify)
  },
  configurePreviewServer: (server) => {
    server.middlewares.use(rewriteVerify)
  },
}

function rewriteVerify(
  req: { url?: string },
  _res: unknown,
  next: () => void,
) {
  const [path, query] = (req.url ?? '').split('?')
  if (/^\/verify(\/[^/]+)?$/.test(path) && path !== '/verify/index.html') {
    req.url = `/verify/index.html${query === undefined ? '' : `?${query}`}`
  }
  // Vercel serves /lounge from lounge/index.html; the dev and preview servers need the slash.
  if (path === '/lounge') {
    req.url = `/lounge/index.html${query === undefined ? '' : `?${query}`}`
  }
  next()
}

export default defineConfig({
  plugins: [react(), verifyRewrite],
  build: {
    rollupOptions: {
      input: {
        main: page('index.html'),
        privacy: page('privacy/index.html'),
        terms: page('terms/index.html'),
        deleteAccount: page('delete-account/index.html'),
        verify: page('verify/index.html'),
        lounge: page('lounge/index.html'),
      },
    },
  },
})
