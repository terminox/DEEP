// Codes a person can read out, type or scan: Crockford base32 from
// crypto.randomInt, five bits a character. Each caller picks the length, and so
// how hard its codes are to guess.
import crypto from "node:crypto";

const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";

/** A fresh code, stored and compared without hyphens. */
export function generateCode(length: number): string {
  let code = "";
  for (let i = 0; i < length; i += 1) code += ALPHABET[crypto.randomInt(ALPHABET.length)];
  return code;
}

/**
 * The stored form of whatever a person typed or scanned, or null when it cannot
 * be a code. Case, hyphens and spaces are ignored, and the Crockford look-alikes
 * read as the digits they resemble: I and L as 1, O as 0.
 */
export function normalizeCode(input: string, length: number): string | null {
  const code = input
    .toUpperCase()
    .replace(/[\s-]/g, "")
    .replace(/[IL]/g, "1")
    .replace(/O/g, "0");
  return code.length === length && [...code].every((c) => ALPHABET.includes(c)) ? code : null;
}

/** "K7M2Q9XH4TAB" → "K7M2-Q9XH-4TAB". */
export function displayCode(code: string): string {
  return code.match(/.{1,4}/g)!.join("-");
}
