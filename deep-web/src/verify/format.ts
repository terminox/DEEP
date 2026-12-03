// Dates in a passport are calendar days, not instants. They are built from their parts in UTC and
// formatted in UTC, so no viewer's time zone can move them. Thai uses the Gregorian year on
// purpose: the PDF is printed in English, and a Buddhist year would read as a different date.
import type { Language } from '../legal/document.ts'
import type { Day } from './record.ts'

const locales: Record<Language, string> = { en: 'en-GB', th: 'th-TH' }

const dateFormat = (language: Language, timeZone: string) =>
  new Intl.DateTimeFormat(locales[language], {
    dateStyle: 'long',
    calendar: 'gregory',
    numberingSystem: 'latn',
    timeZone,
  })

// Keeps the Thai era marker with its year when a date wraps.
const keepEraWithYear = (formatted: string): string => formatted.replace('ค.ศ. ', 'ค.ศ.\u00a0')

export const formatDay = (value: Day, language: Language): string => {
  const [year, month, dayOfMonth] = value.split('-').map(Number)
  const date = new Date(0)
  date.setUTCFullYear(year, month - 1, dayOfMonth)
  return keepEraWithYear(dateFormat(language, 'UTC').format(date))
}

/** The calendar date of an instant in the zone the record was issued in. */
export const formatIssued = (instant: string, timeZone: string, language: Language): string =>
  keepEraWithYear(dateFormat(language, timeZone).format(new Date(instant)))

export const formatCount = (value: number, language: Language): string =>
  new Intl.NumberFormat(locales[language], { numberingSystem: 'latn' }).format(value)
