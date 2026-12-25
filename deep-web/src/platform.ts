export type Platform = 'ios' | 'android' | 'other'

export function currentPlatform(): Platform {
  const ua = navigator.userAgent
  // iPadOS reports itself as a Mac, but a Mac has no touch screen.
  if (/iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) return 'ios'
  return /Android/.test(ua) ? 'android' : 'other'
}
