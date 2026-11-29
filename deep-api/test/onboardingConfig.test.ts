import { test } from "node:test";
import assert from "node:assert/strict";

// env.ts parses process.env once at module load and serialize.ts reaches it, so
// pin the base URL before the first dynamic import (see test/playlist.test.ts).
process.env.PUBLIC_BASE_URL = "https://deep.example.com";
const { serializeOnboardingConfig } = await import("../src/lib/serialize.js");

test("onboarding config carries the paywall switch it is given", () => {
  assert.equal(serializeOnboardingConfig([], [], { showPaywall: false }).showPaywall, false);
  assert.equal(serializeOnboardingConfig([], [], { showPaywall: true }).showPaywall, true);
});

test("the switch sits beside the content, which is unchanged", () => {
  const config = serializeOnboardingConfig([], [], { showPaywall: false });
  assert.deepEqual(Object.keys(config).sort(), ["mindTrees", "questions", "showPaywall"]);
});
