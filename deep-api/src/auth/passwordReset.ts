import crypto from "node:crypto";
import { env } from "../env.js";

/** How long an emailed code stays good. */
export const RESET_CODE_TTL_MS = 15 * 60 * 1000;

/** Wrong guesses a code survives; the next one kills it. */
export const RESET_CODE_MAX_ATTEMPTS = 5;

/** Six digits, zero-padded, from a CSPRNG. */
export function generateResetCode(): string {
  return crypto.randomInt(0, 1_000_000).toString().padStart(6, "0");
}

/**
 * The stored form of a code. Keyed by the server secret and bound to the
 * member: six digits are only a million candidates, so a plain hash in a leaked
 * database would be reversed in milliseconds.
 */
export function hashResetCode(userId: string, code: string): string {
  return crypto.createHmac("sha256", env.JWT_SECRET).update(`${userId}:${code}`).digest("hex");
}

/** Constant-time check of a typed code against a stored hash. */
export function resetCodeMatches(userId: string, code: string, storedHash: string): boolean {
  const presented = Buffer.from(hashResetCode(userId, code), "hex");
  const stored = Buffer.from(storedHash, "hex");
  return presented.length === stored.length && crypto.timingSafeEqual(presented, stored);
}
