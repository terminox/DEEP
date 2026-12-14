package io.appbeyond.freelance.deep.deeplink

import org.junit.jupiter.api.DisplayName
import org.junit.jupiter.api.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class DeepLinkTest {

  @Test
  @DisplayName("https deeppeace.space /lounge and /lounge/ open Fuku's Lounge")
  fun lounge() {
    assertEquals(DeepLink.FukuLounge, DeepLink.parse("https", "deeppeace.space", "/lounge"))
    assertEquals(DeepLink.FukuLounge, DeepLink.parse("https", "deeppeace.space", "/lounge/"))
  }

  @Test
  @DisplayName("the host is case-insensitive")
  fun hostCase() {
    assertEquals(DeepLink.FukuLounge, DeepLink.parse("https", "DeepPeace.Space", "/lounge"))
  }

  @Test
  @DisplayName("other paths, hosts, schemes and missing parts are not links")
  fun rejected() {
    assertNull(DeepLink.parse("https", "deeppeace.space", "/verify/abc"))
    assertNull(DeepLink.parse("https", "deeppeace.space", "/lounge/x"))
    assertNull(DeepLink.parse("https", "deeppeace.space", "/"))
    assertNull(DeepLink.parse("https", "deeppeace.space", ""))
    assertNull(DeepLink.parse("https", "example.com", "/lounge"))
    assertNull(DeepLink.parse("https", "www.deeppeace.space", "/lounge"))
    assertNull(DeepLink.parse("http", "deeppeace.space", "/lounge"))
    assertNull(DeepLink.parse(null, "deeppeace.space", "/lounge"))
    assertNull(DeepLink.parse("https", null, "/lounge"))
    assertNull(DeepLink.parse("https", "deeppeace.space", null))
  }
}
