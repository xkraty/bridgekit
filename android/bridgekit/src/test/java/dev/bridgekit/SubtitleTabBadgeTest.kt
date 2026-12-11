package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SubtitleTabBadgeTest {
    @Test
    fun decodesASubtitle() {
        assertEquals(SubtitleRequest("Thu 11 Dec"), SubtitleRequest.decode("""{"subtitle":"Thu 11 Dec"}"""))
        assertNull(SubtitleRequest.decode("{}"))
    }

    @Test
    fun badgesAreNumbersDotsOrNothing() {
        assertEquals(TabBadgeRequest.Badge.Count(3), TabBadgeRequest(1, "3").badge)
        assertEquals(TabBadgeRequest.Badge.Dot, TabBadgeRequest(1, "new").badge)
        assertEquals(TabBadgeRequest.Badge.None, TabBadgeRequest(1, "0").badge)
        assertEquals(TabBadgeRequest.Badge.None, TabBadgeRequest(1, " ").badge)
        assertEquals(TabBadgeRequest.Badge.None, TabBadgeRequest(1).badge)
        assertEquals(TabBadgeRequest(0, ""), TabBadgeRequest.decode("""{"tab":0,"value":""}"""))
    }
}
