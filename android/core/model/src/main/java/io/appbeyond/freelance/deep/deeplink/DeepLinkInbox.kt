package io.appbeyond.freelance.deep.deeplink

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * The one opened link waiting to be acted on. The activity offers it, the root
 * clears it when nobody is signed in, and the signed-in shell consumes it.
 */
class DeepLinkInbox {
  private val link = MutableStateFlow<DeepLink?>(null)

  val pending: StateFlow<DeepLink?> = link

  fun offer(link: DeepLink) {
    this.link.value = link
  }

  fun clear() {
    link.value = null
  }
}
