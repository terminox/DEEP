import { test } from "node:test";
import assert from "node:assert/strict";

process.env.JWT_SECRET ??= "test-secret";
process.env.DATABASE_URL ??= "postgresql://test@localhost:5432/test";
const { ACCEPT_WINDOW_MS, INVITE_CODE_LENGTH, isWithinAcceptWindow } = await import("../src/lib/invites.js");
const { displayCode, generateCode, normalizeCode } = await import("../src/lib/shortCode.js");

test("an invite code survives being shown, retyped and misread", () => {
  const code = generateCode(INVITE_CODE_LENGTH);
  assert.match(displayCode(code), /^.{4}-.{4}$/);
  assert.equal(normalizeCode(displayCode(code).toLowerCase(), INVITE_CODE_LENGTH), code);
  assert.equal(normalizeCode("oil0-0000", INVITE_CODE_LENGTH), "01100000");
  assert.equal(normalizeCode("K7M2-Q9XH-4TAB", INVITE_CODE_LENGTH), null, "a passport code is not an invite");
});

test("an invite can be accepted for a week after signing up", () => {
  const joined = new Date("2026-12-23T03:00:00Z");
  const after = (ms: number) => new Date(joined.getTime() + ms);
  assert.equal(isWithinAcceptWindow(joined, after(0)), true);
  assert.equal(isWithinAcceptWindow(joined, after(ACCEPT_WINDOW_MS)), true);
  assert.equal(isWithinAcceptWindow(joined, after(ACCEPT_WINDOW_MS + 1)), false);
});
