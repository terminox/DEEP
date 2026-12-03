// Mirrors the server's normalizeCode (deep-api/src/lib/passport/code.ts), so a code the
// server could never match is answered here without a request.

const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'
const CODE_LENGTH = 12
const CODE_PATTERN = new RegExp(`^[${ALPHABET}]{${CODE_LENGTH}}$`)

/** The code as XXXX-XXXX-XXXX, or null when it cannot be one. */
export const normalizeCode = (input: string): string | null => {
  const code = input
    .toUpperCase()
    .replace(/[\s-]/g, '')
    .replace(/[IL]/g, '1')
    .replace(/O/g, '0')
  return CODE_PATTERN.test(code) ? code.match(/.{4}/g)!.join('-') : null
}
