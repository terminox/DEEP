// What the public verify route returns, and the one place that decides whether to believe it.
// The response is untrusted: parseIssue either returns a fully typed Issue or null, and nothing
// downstream re-checks a field.

export type Day = string

export type Stage = { name: string; reached: boolean; reachedOn: Day | null }

export type Plant = { name: string; tagline: string; sunlight: number; stages: Stage[] }

export type Cause = { label: string; hearts: number; firstGivenOn: Day | null }

export type PassportRecord = {
  locale: 'en' | 'th'
  timezone: string
  holder: { name: string; memberSince: Day }
  plants: Plant[]
  practice: { sessions: number; minutes: number; practiceDays: number; firstSessionOn: Day | null }
  pause: { attended: number; firstOn: Day | null }
  compassion: Cause[]
  peaceMessages: { count: number; firstOn: Day | null }
}

export type Issue = {
  displayCode: string
  issuedAt: string
  passport: PassportRecord
}

class Invalid extends Error {}

const fail = (path: string): never => {
  throw new Invalid(path)
}

const record = (value: unknown, path: string): Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : fail(path)

const list = (value: unknown, path: string): unknown[] => (Array.isArray(value) ? value : fail(path))

const text = (value: unknown, path: string): string =>
  typeof value === 'string' && value.length > 0 ? value : fail(path)

const bool = (value: unknown, path: string): boolean => (typeof value === 'boolean' ? value : fail(path))

const count = (value: unknown, path: string): number =>
  typeof value === 'number' && Number.isSafeInteger(value) && value >= 0 ? value : fail(path)

const isDay = (value: unknown): value is Day => {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false
  const [year, month, dayOfMonth] = value.split('-').map(Number)
  const date = new Date(0)
  date.setUTCFullYear(year, month - 1, dayOfMonth)
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === dayOfMonth
}

const day = (value: unknown, path: string): Day => (isDay(value) ? value : fail(path))

const optionalDay = (value: unknown, path: string): Day | null => (value === null ? null : day(value, path))

const timezone = (value: unknown, path: string): string => {
  const name = text(value, path)
  try {
    new Intl.DateTimeFormat('en', { timeZone: name })
  } catch {
    fail(path)
  }
  return name
}

const instant = (value: unknown, path: string): string =>
  typeof value === 'string' && !Number.isNaN(Date.parse(value)) ? value : fail(path)

const parseStage = (value: unknown, path: string): Stage => {
  const stage = record(value, path)
  return {
    name: text(stage.name, `${path}.name`),
    reached: bool(stage.reached, `${path}.reached`),
    reachedOn: optionalDay(stage.reachedOn, `${path}.reachedOn`),
  }
}

const parsePlant = (value: unknown, path: string): Plant => {
  const plant = record(value, path)
  return {
    name: text(plant.name, `${path}.name`),
    tagline: typeof plant.tagline === 'string' ? plant.tagline : '',
    sunlight: count(plant.sunlight, `${path}.sunlight`),
    stages: list(plant.stages, `${path}.stages`).map((stage, i) => parseStage(stage, `${path}.stages[${i}]`)),
  }
}

const parseCause = (value: unknown, path: string): Cause => {
  const cause = record(value, path)
  return {
    label: text(cause.label, `${path}.label`),
    hearts: count(cause.hearts, `${path}.hearts`),
    firstGivenOn: optionalDay(cause.firstGivenOn, `${path}.firstGivenOn`),
  }
}

const parseRecord = (value: unknown): PassportRecord => {
  const root = record(value, 'passport')
  if (root.schemaVersion !== 1) fail('passport.schemaVersion')
  if (root.locale !== 'en' && root.locale !== 'th') fail('passport.locale')
  const holder = record(root.holder, 'holder')
  const practice = record(root.practice, 'practice')
  const pause = record(root.pause, 'pause')
  const messages = record(root.peaceMessages, 'peaceMessages')
  return {
    locale: root.locale as 'en' | 'th',
    timezone: timezone(root.timezone, 'timezone'),
    holder: {
      name: text(holder.name, 'holder.name'),
      memberSince: day(holder.memberSince, 'holder.memberSince'),
    },
    plants: list(root.plants, 'plants').map((plant, i) => parsePlant(plant, `plants[${i}]`)),
    practice: {
      sessions: count(practice.sessions, 'practice.sessions'),
      minutes: count(practice.minutes, 'practice.minutes'),
      practiceDays: count(practice.practiceDays, 'practice.practiceDays'),
      firstSessionOn: optionalDay(practice.firstSessionOn, 'practice.firstSessionOn'),
    },
    pause: {
      attended: count(pause.attended, 'pause.attended'),
      firstOn: optionalDay(pause.firstOn, 'pause.firstOn'),
    },
    compassion: list(root.compassion, 'compassion').map((cause, i) => parseCause(cause, `compassion[${i}]`)),
    peaceMessages: {
      count: count(messages.count, 'peaceMessages.count'),
      firstOn: optionalDay(messages.firstOn, 'peaceMessages.firstOn'),
    },
  }
}

export const parseIssue = (body: unknown): Issue | null => {
  try {
    const issue = record(record(body, 'body').issue, 'issue')
    return {
      displayCode: text(issue.displayCode, 'issue.displayCode'),
      issuedAt: instant(issue.issuedAt, 'issue.issuedAt'),
      passport: parseRecord(issue.passport),
    }
  } catch (error) {
    if (error instanceof Invalid) return null
    throw error
  }
}
