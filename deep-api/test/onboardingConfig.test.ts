import { test } from "node:test";
import assert from "node:assert/strict";

// env.ts parses process.env once at module load and serialize.ts reaches it, so
// pin the base URL before the first dynamic import (see test/playlist.test.ts).
process.env.PUBLIC_BASE_URL = "https://deep.example.com";
const { serializeOnboardingConfig } = await import("../src/lib/serialize.js");

const off = { showPaywall: false, showForgotPassword: false, inviteHearts: false };

test("onboarding config carries the paywall switch it is given", () => {
  assert.equal(serializeOnboardingConfig([], [], off).showPaywall, false);
  assert.equal(serializeOnboardingConfig([], [], { ...off, showPaywall: true }).showPaywall, true);
});

test("onboarding config carries the forgot-password switch it is given", () => {
  assert.equal(serializeOnboardingConfig([], [], off).showForgotPassword, false);
  assert.equal(
    serializeOnboardingConfig([], [], { ...off, showForgotPassword: true }).showForgotPassword,
    true,
  );
});

test("onboarding config carries the hearts-for-invites switch it is given", () => {
  assert.equal(serializeOnboardingConfig([], [], off).inviteHearts, false);
  assert.equal(serializeOnboardingConfig([], [], { ...off, inviteHearts: true }).inviteHearts, true);
});

test("the switches sit beside the content, which is unchanged", () => {
  const config = serializeOnboardingConfig([], [], off);
  assert.deepEqual(Object.keys(config).sort(), [
    "inviteHearts",
    "mindTrees",
    "questions",
    "showForgotPassword",
    "showPaywall",
  ]);
});
