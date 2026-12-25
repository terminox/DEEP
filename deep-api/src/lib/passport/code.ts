// Passport issue codes and content hashing.
import crypto from "node:crypto";

/**
 * About 60 bits. That entropy is the whole defence against guessing: there is
 * no per-IP limiter on the public route, because trustProxy makes req.ip
 * spoofable.
 */
export const CODE_LENGTH = 12;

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
