package io.appbeyond.freelance.deep.deeplink

/** Where an opened `https://deeppeace.space/...` link asks to land. */
enum class DeepLink {
  /** `https://deeppeace.space/lounge` — Fuku's Lounge. */
  FukuLounge;

  companion object {
    /** The link's parts, as the platform hands them over; anything DEEP doesn't route is `null`. */
    fun parse(scheme: String?, host: String?, path: String?): DeepLink? {
      if (scheme != "https") return null
      if (host == null || !host.equals("deeppeace.space", ignoreCase = true)) return null
      return when (path) {
        "/lounge", "/lounge/" -> FukuLounge
        else -> null
      }
    }
  }
}
