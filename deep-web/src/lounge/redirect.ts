import { currentPlatform } from '../platform.ts'
import { appStoreURL, playStoreURL } from '../stores.ts'

/** Phones have no use for this page: send them to their store. Returns true if it navigated. */
export function redirectToStore(): boolean {
  const platform = currentPlatform()
  if (platform === 'other') return false
  location.replace(platform === 'ios' ? appStoreURL : playStoreURL)
  return true
}
