// Mirrors the server's normalizeCode (deep-api/src/lib/shortCode.ts), so a code the server could
// never match is answered here without a request.

const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'

/** The code as the server stores it, without hyphens, or null when it cannot be one. */
export const normalizeCode = (input: string, length: number): string | null => {
  const code = input
    .toUpperCase()
    .replace(/[\s-]/g, '')
    .replace(/[IL]/g, '1')
    .replace(/O/g, '0')
  return new RegExp(`^[${ALPHABET}]{${length}}$`).test(code) ? code : null
}

/** "K7M2Q9XH" as "K7M2-Q9XH". */
export const displayCode = (code: string): string => code.match(/.{1,4}/g)!.join('-')
