# DEEP infrastructure (Pulumi + GCP)

One stack, one GCP project:

| Stack | GCP project | Region | DB tier | Cloud Run scaling | URL |
|---|---|---|---|---|---|
| `production` | `graphite-girder-509905-i2` | `asia-southeast1` | `db-f1-micro` | 0 → **1 (hard max)** | `*.run.app` (no custom domain yet) |

**Resources:** Artifact Registry (Docker) · Cloud SQL Postgres 15 (unix-socket only, no public
clients) · private GCS media bucket FUSE-mounted at `MEDIA_DIR=/media` (uploads + streaming need no
code changes and survive revisions) · Secret Manager (`DATABASE_URL`, `JWT_SECRET`,
`ADMIN_BOOTSTRAP_PASSWORD`, plus optional `REVENUECAT_WEBHOOK_AUTH` / `REVENUECAT_SECRET_API_KEY`) · dedicated runtime SA + least-privilege IAM · Cloud Run v2 service
(gen2) · one-shot Prisma migrate Job.

**`maxInstances` must stay 1**: Global Pause presence is an in-memory Map
(`deep-api/src/lib/pausePresence.ts`). Externalize it (Redis) before raising.

## One-time setup

```bash
# The project (graphite-girder-509905-i2, "DEEP ", org deeppeace.space) is owned by the client;
# billing is theirs. Deploying needs Owner (or IAM Admin) — the stack creates IAM bindings.
gcloud auth configure-docker asia-southeast1-docker.pkg.dev --quiet

cd infra && npm install
pulumi stack init production
pulumi config set --secret deep:jwtSecret "$(openssl rand -hex 32)"
pulumi config set --secret deep:adminBootstrapPassword "$(openssl rand -base64 18)"
pulumi up   # first run deploys a placeholder image so the registry exists before any push
```

### DEEP Premium (RevenueCat) secrets — optional

Both are optional: while unset, `POST /webhooks/revenuecat` and `POST /me/entitlement/refresh`
answer 503 `not_configured` and everything else runs. Each becomes a Secret Manager secret (and
an env ref on the service) only once set.

```bash
# The exact Authorization header value RevenueCat will send. Generate it, then paste the SAME
# string into RevenueCat → Project settings → Integrations → Webhooks → Authorization header.
pulumi config set --secret deep:revenuecatWebhookAuth "Bearer $(openssl rand -hex 32)"
pulumi config get deep:revenuecatWebhookAuth   # copy into the RevenueCat dashboard

# RevenueCat secret API key (sk_…, Project settings → API keys) for server-side refreshes.
pulumi config set --secret deep:revenuecatSecretApiKey sk_...

pulumi up
```

Plain (non-secret) config, already defaulted: `deep:revenuecatEntitlementId` (`deep_premium`) and
`deep:revenuecatAcceptSandbox` (`true`). **Keep it true after launch.** App Review buys with
sandbox accounts on every submission, so `false` would leave the reviewer on a paywall that
never unlocks and get each update rejected. TestFlight purchases are sandbox too; if those
grants ever need clearing, every row stores its environment
(`UPDATE subscriptions SET "revokedAt" = now() WHERE environment = 'SANDBOX'`).

### Forgot-password email (Resend) — optional

While `deep:resendApiKey` is unset, `POST /auth/password/forgot` answers 503 `not_configured`
and the apps say the code can't be sent right now. To turn it on:

1. Create a Resend account and add the domain `deeppeace.space` (Domains → Add domain).
2. Add the DNS records Resend lists (SPF/DKIM TXT + MX on a `send` subdomain) where
   deeppeace.space's DNS is hosted, and wait until Resend shows the domain as Verified.
3. Create an API key with "Sending access" for that domain, then:

```bash
pulumi config set --secret deep:resendApiKey re_...
# Optional; this is the default. The address's domain must be the verified one.
pulumi config set deep:mailFrom "DEEP <hello@deeppeace.space>"
pulumi up
```

## Deploy

```bash
# 1. Build + push the backend image (from repo root; Apple Silicon → force amd64).
REGION=asia-southeast1; PROJECT=graphite-girder-509905-i2; SHA=$(git rev-parse --short HEAD)
IMAGE=$REGION-docker.pkg.dev/$PROJECT/backend/api:$SHA
docker buildx build --platform linux/amd64 -t $IMAGE --push deep-api

# 2. Migrate with the new image BEFORE it serves traffic. A revision that reads
#    a column the database doesn't have yet answers 500, sign-in included. (The
#    job name is Pulumi-generated — always resolve it from the stack output.)
cd infra
JOB=$(pulumi stack output migrateJob)
gcloud run jobs update "$JOB" --image $IMAGE --region $REGION --project $PROJECT
gcloud run jobs execute "$JOB" --region $REGION --project $PROJECT --wait

# 3. Point the stack at the new image and apply.
pulumi config set deep:image $IMAGE
pulumi up

# 4. Smoke check.
curl -fsS "$(pulumi stack output apiEndpoint)/health"
```

### Seeding (once, not per deploy)

The seed wipes and reinserts the content tables (never users), so admin-made content edits would be
clobbered — run it only on a fresh database, via an args override on the migrate job:

```bash
gcloud run jobs execute "$(pulumi stack output migrateJob)" \
  --region asia-southeast1 --project graphite-girder-509905-i2 \
  --args tsx,prisma/seed.ts --wait
```

## Notes

- **Stack `production-legacy`** is the old `deep-production-app` deployment (offline since
  2026-09-27, billing unlinked). Its state is kept only for reference; never `pulumi up` it.

- **Secrets** live in Secret Manager and are injected as secret env refs; the backend reads plain
  `process.env` (`src/env.ts` prefers process env over `.env`).
- **DATABASE_URL** is assembled in `components/database.ts` in the Cloud SQL unix-socket form
  (`?host=/cloudsql/...&connection_limit=5`) and stored whole in Secret Manager.
- **PUBLIC_BASE_URL** is the deterministic Cloud Run URL
  (`https://deep-api-<projectNumber>.<region>.run.app`), computed in `components/service.ts` — the
  service name is pinned to `deep-api` to keep it stable. It is the security boundary for media
  URLs; never remove it.
- **Prod env deliberately omits** `ALLOW_TIME_OVERRIDE` (dev time-travel routes),
  `ALLOW_DEV_ENTITLEMENT` (dev DEEP Premium flip route) and GeoIP config (degrades to country-only
  presence).
- **Artifact Registry cleanup** runs in dry-run mode initially; set `cleanupPolicyDryRun: false`
  in `components/artifactRegistry.ts` once the would-be deletions look right.
- **Handover to a client** = relink billing + grant them `roles/owner`; nothing in the stack
  hardcodes the personal account.
