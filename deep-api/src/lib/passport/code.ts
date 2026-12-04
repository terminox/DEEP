// Passport issue codes and content hashing.
//
// A code is 12 Crockford base32 characters from crypto.randomInt, about 60
// bits. That entropy is the whole defence against guessing: there is no per-IP
// limiter on the public route, because trustProxy makes req.ip spoofable.
import crypto from "node:crypto";

const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
export const CODE_LENGTH = 12;
const CODE_PATTERN = new RegExp(`^[${ALPHABET}]{${CODE_LENGTH}}$`);

/** A fresh code, stored and compared without hyphens. */
export function generateCode(): string {
  let code = "";
  for (let i = 0; i < CODE_LENGTH; i += 1) code += ALPHABET[crypto.randomInt(ALPHABET.length)];
  return code;
}

/**
 * The stored form of whatever a person typed or scanned, or null when it cannot
 * be a code. Case, hyphens and spaces are ignored, and the Crockford look-alikes
 * read as the digits they resemble: I and L as 1, O as 0.
 */
export function normalizeCode(input: string): string | null {
  const code = input
    .toUpperCase()
    .replace(/[\s-]/g, "")
    .replace(/[IL]/g, "1")
    .replace(/O/g, "0");
  return CODE_PATTERN.test(code) ? code : null;
}

/** "K7M2Q9XH4TAB" → "K7M2-Q9XH-4TAB". */
export function displayCode(code: string): string {
  return code.match(/.{1,4}/g)!.join("-");
}

function canonical(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(canonical);
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(
      Object.keys(value)
        .sort()
        .map((key) => [key, canonical((value as Record<string, unknown>)[key])]),
    );
  }
  return value;
}

/** sha256 hex of the value serialized with every object's keys sorted. */
export function contentHash(value: unknown): string {
  return crypto.createHash("sha256").update(JSON.stringify(canonical(value))).digest("hex");
}
