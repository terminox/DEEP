// Pure rules for mood entries: which day keys are real, which are still to
// come, and how a note is cleaned before it is stored.

export const MOOD_NOTE_MAX = 1000;

const DAY_KEY_SHAPE = /^(\d{4})-(\d{2})-(\d{2})$/;

/** A real Gregorian calendar date written "YYYY-MM-DD" (so not 2026-02-30). */
export function isValidDayKey(dayKey: string): boolean {
  const match = DAY_KEY_SHAPE.exec(dayKey);
  if (!match) return false;
  const [year, month, day] = [Number(match[1]), Number(match[2]), Number(match[3])];
  if (year < 1) return false;
  // Date.UTC rolls an impossible date over (Feb 30 -> Mar 2), so a round trip
  // that changes any component means the input was not a real day.
  const d = new Date(Date.UTC(year, month - 1, day));
  d.setUTCFullYear(year);
  return d.getUTCFullYear() === year && d.getUTCMonth() === month - 1 && d.getUTCDate() === day;
}

/** Whether `dayKey` is later than `today`. Both must be valid day keys. */
export function isFutureDayKey(dayKey: string, today: string): boolean {
  // Zero-padded year-month-day sorts the same as it reads.
  return dayKey > today;
}

/** Trimmed note, or null when nothing but whitespace (or nothing) was sent. */
export function normalizeNote(note: string | null | undefined): string | null {
  const trimmed = note?.trim() ?? "";
  return trimmed === "" ? null : trimmed;
}

/** Characters, not UTF-16 units, so an emoji counts once like it does on screen. */
export function isNoteWithinLimit(note: string): boolean {
  return Array.from(note).length <= MOOD_NOTE_MAX;
}
