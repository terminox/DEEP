import { test } from "node:test";
import assert from "node:assert/strict";

// env.ts parses process.env at import; pin what it requires. No database.
process.env.JWT_SECRET = "test-secret";
process.env.DATABASE_URL ??= "postgresql://test@localhost:5432/test";
const { generateResetCode, hashResetCode, resetCodeMatches } = await import(
  "../src/auth/passwordReset.js"
);
const { passwordResetEmail } = await import("../src/lib/resetEmail.js");

test("codes are always six digits", () => {
  for (let i = 0; i < 2_000; i++) assert.match(generateResetCode(), /^\d{6}$/);
});

test("a code matches only for the member it was issued to", () => {
  const stored = hashResetCode("user-a", "042317");
  assert.equal(resetCodeMatches("user-a", "042317", stored), true);
  assert.equal(resetCodeMatches("user-a", "042318", stored), false);
  assert.equal(resetCodeMatches("user-b", "042317", stored), false);
});

test("the stored hash is not the code", () => {
  assert.doesNotMatch(hashResetCode("user-a", "042317"), /042317/);
});

test("a malformed stored hash never matches", () => {
  assert.equal(resetCodeMatches("user-a", "042317", "not-hex"), false);
});

test("the email is English by default and Thai on request", () => {
  const en = passwordResetEmail("a@deep.test", "Mai", "123456", null);
  assert.equal(en.subject, "Your DEEP password reset code");
  assert.match(en.text, /123456/);
  assert.match(en.html, /123456/);

  const th = passwordResetEmail("a@deep.test", "Mai", "123456", "th");
  assert.match(th.subject, /DEEP/);
  assert.match(th.text, /รหัสผ่าน/);
});

test("the display name is escaped in the HTML", () => {
  const email = passwordResetEmail("a@deep.test", "<b>Mai</b>", "123456", null);
  assert.doesNotMatch(email.html, /<b>Mai/);
  assert.match(email.text, /<b>Mai<\/b>/);
});
