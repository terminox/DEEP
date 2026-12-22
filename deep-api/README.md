# deep-api

Backend for the DEEP app — auth (email/password), onboarding, and DEEP Sound content. Fastify + Prisma + Postgres (TypeScript).

## Requirements
- Node 22+
- Docker (for local Postgres)

## First-time setup

```bash
npm install
cp .env.example .env          # already present for local dev
npm run db:up                 # start Postgres (docker, host port 5434)
npm run db:migrate            # apply schema
npm run db:seed               # seed 5 categories / 20 collections / 67 tracks + onboarding config
npm run dev                   # start on http://localhost:8080 (watch mode)
```

The first run bootstraps an admin from `ADMIN_BOOTSTRAP_EMAIL` / `ADMIN_BOOTSTRAP_PASSWORD`
(default `admin@deep.local` / `deepadmin123`).

Optional: set `MAXMIND_LICENSE_KEY` and run `npm run geoip:update` to enable real IP-based
locations for Global Pause participants; without it, participants fall back to locale-country
presence only. To exercise the globe without real participants, use
`scripts/pause-fake-location.sh` (`off` / `fixed` / `scatter` / `drip`) against a server running
with `ALLOW_TIME_OVERRIDE=true`.

Optional: DEEP Premium truth comes from RevenueCat. Set `REVENUECAT_WEBHOOK_AUTH` (the exact
`Authorization` header value configured on the webhook in the RevenueCat dashboard) to accept
`POST /webhooks/revenuecat`, and `REVENUECAT_SECRET_API_KEY` (an `sk_…` key) to enable the
server-side `POST /me/entitlement/refresh`; without them those two routes answer 503
`not_configured` and everything else — including `npm test` and the verify scripts — runs as
normal. `REVENUECAT_ENTITLEMENT_ID` defaults to `deep_premium`; `REVENUECAT_ACCEPT_SANDBOX=true`
applies sandbox (TestFlight) events, which are otherwise recorded but ignored. Whether a user is
premium is decided only by `isPremiumNow` in `src/lib/entitlement.ts`, on the real clock. For QA
without a purchase, `ALLOW_DEV_ENTITLEMENT=true` enables `POST /dev/premium`. See
`DEVELOPMENT.md` for exercising the webhook locally and against RevenueCat.

> Ports: Postgres is on **5434** (5432/5433 are used by the sibling caregiver/heartlog
> projects). The API is on **8080**.

## API surface

Auth (public): `POST /auth/signup`, `POST /auth/login`, `POST /auth/refresh`, `POST /auth/logout`, `GET /me`
(signup, login and `/me` return `entitlement` beside `user`: `{ active, productId, expiresAt,
willRenew, periodType, inGracePeriod, store }` — inactive, never missing, for a non-subscriber)
DEEP Premium: `POST /webhooks/revenuecat` (RevenueCat only; static `Authorization` header),
`POST /me/entitlement/refresh` (auth; re-reads RevenueCat server-side, one per user per 30s);
dev only, with `ALLOW_DEV_ENTITLEMENT`: `POST /dev/premium { userId | email, active }`
Onboarding: `GET /onboarding/config`, `GET /me/onboarding`, `PUT /me/onboarding`
Share & Invite: `GET /me/friends` (the member's code, who invited them, who joined through them, and whether they
can still accept an invite), `POST /me/invite/accept { code }` (within seven days of signing up; accepting the same
code again is a no-op), `DELETE /me/friends/:id` (hides the connection from both people, for good). There is no public
code lookup, so a link never says whose it is. Both people receive 5 hearts after the new member's first practice,
once per invite, while the `inviteHearts` remote switch is on (`src/lib/invites.ts`).

Growth Passport (DEEP Premium; 403 `premium_locked` otherwise): `GET /me/passport` (the live record plus
`latestIssue`), `POST /me/passport/issues { holderName? }` (freezes the record under a 12-character code; 200 with
the latest issue when nothing changed, 201 for a new one, 429 `rate_limited` past 20 new issues per rolling 24h);
public: `GET /passport/verify/:code` (the frozen record; 404 `passport_not_found` for any unknown or malformed code).
`PASSPORT_VERIFY_BASE_URL` (default `https://deeppeace.space/verify`) is where the printed QR code points.
DEEP Sound (public): `GET /sound/home`, `GET /sound/collections/:id`, `GET /sound/tracks/:id/lyrics?lang=`
Media: `GET /media/audio/:file` (supports HTTP range → streaming)
Admin (role=ADMIN): `POST /admin/auth/login`; CRUD + `/reorder` for `/admin/categories`,
`/admin/collections`, `/admin/tracks`; `POST /admin/tracks/:id/audio` (multipart);
`GET|PUT|DELETE /admin/tracks/:id/lyrics[/:lang]`; `GET /admin/users`.

Auth is JWT access token + rotating refresh session (reuse detection revokes the session).

## Scripts
`dev` · `start` · `build` · `typecheck` · `test` · `db:up` · `db:down` · `db:migrate` · `db:reset` · `db:seed` · `geoip:update` ·
`verify:safe-publish` · `verify:revenuecat` · `verify:mood` · `verify:passport` · `verify:invites` (all end-to-end against a throwaway `*_verify` database — see the header of each script)
