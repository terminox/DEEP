import { appStoreURL, playStoreURL } from '../stores.ts'

/** Phones have no use for this page: send them to their store. Returns true if it navigated. */
export function redirectToStore(): boolean {
  const ua = navigator.userAgent
  // iPadOS reports itself as a Mac, but a Mac has no touch screen.
  const ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)
  const target = ios ? appStoreURL : /Android/.test(ua) ? playStoreURL : null
  if (target === null) return false
  location.replace(target)
  return true
}
