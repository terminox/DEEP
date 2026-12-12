// Typed, per-stack configuration for the DEEP infrastructure. Non-secret values
// live in `Pulumi.<stack>.yaml`; secrets are set encrypted with
// `pulumi config set --secret deep:<key> <value>` and surfaced here as
// `pulumi.Output<string>`. The GCP project + region come from the standard
// `gcp:project` / `gcp:region` config the provider already reads.

import * as pulumi from "@pulumi/pulumi";
import * as gcp from "@pulumi/gcp";

const cfg = new pulumi.Config("deep");
const gcpCfg = new pulumi.Config("gcp");

export const project = gcpCfg.require("project");
export const region = gcpCfg.get("region") ?? "asia-southeast1";

export const config = {
  project,
  region,

  // Compute / scaling.
  //
  // maxInstances MUST stay 1: Global Pause presence lives in an in-memory Map
  // (deep-api/src/lib/pausePresence.ts) that a second instance would split-brain.
  // Never raise it without externalizing that state (Redis).
  dbTier: cfg.get("dbTier") ?? "db-f1-micro",
  minInstances: cfg.getNumber("minInstances") ?? 0,
  maxInstances: cfg.getNumber("maxInstances") ?? 1,
  // Throttle CPU between requests. Independent of minInstances: a warm min instance
  // with throttled CPU is billed at Cloud Run's idle rate (~$10-15/mo here), while
  // always-allocated CPU on that same instance is ~$50/mo for no benefit to this API.
  cpuIdle: cfg.getBoolean("cpuIdle") ?? true,
  deletionProtection: cfg.getBoolean("deletionProtection") ?? true,

  // The container image to deploy. Set per build:
  //   pulumi config set deep:image <region>-docker.pkg.dev/<proj>/backend/api:<sha>
  // Falls back to a placeholder so the first `pulumi up` can create the
  // Artifact Registry repo before any image exists to push.
  image: cfg.get("image") ?? "us-docker.pkg.dev/cloudrun/container/hello",

  // Admin bootstrap: src/bootstrap.ts upserts this admin account on every boot.
  adminBootstrapEmail: cfg.get("adminBootstrapEmail") ?? "admin@deep.app",

  // DEEP Premium (RevenueCat). The entitlement identifier that means premium,
  // and whether SANDBOX webhook events are applied — true while DEEP ships
  // through TestFlight (TestFlight purchases are sandbox); set it false at
  // public launch.
  revenuecatEntitlementId: cfg.get("revenuecatEntitlementId") ?? "deep_premium",
  // The entitlement identifier that means DEEP Supporter (on every product).
  revenuecatSupporterEntitlementId:
    cfg.get("revenuecatSupporterEntitlementId") ?? "deep_supporter",
  revenuecatAcceptSandbox: cfg.getBoolean("revenuecatAcceptSandbox") ?? true,

  // Forgot-password email: the From header. Its domain must be verified in Resend.
  mailFrom: cfg.get("mailFrom") ?? "DEEP <hello@deeppeace.space>",

  // Secrets (encrypted in the stack file, materialized into Secret Manager).
  jwtSecret: cfg.requireSecret("jwtSecret"),
  adminBootstrapPassword: cfg.requireSecret("adminBootstrapPassword"),
  // Optional: while unset, the matching deep-api route answers 503
  // not_configured (see infra/README.md for how to set them).
  revenuecatWebhookAuth: cfg.getSecret("revenuecatWebhookAuth"),
  revenuecatSecretApiKey: cfg.getSecret("revenuecatSecretApiKey"),
  // Optional: while unset, POST /auth/password/forgot answers 503 not_configured.
  resendApiKey: cfg.getSecret("resendApiKey")
};

// A provider pinned to the configured project/region so every resource lands in
// the right place even when a stack switches projects.
export const provider = new gcp.Provider("gcp", { project, region });
