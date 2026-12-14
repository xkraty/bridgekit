package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** section-index's message and the finger-to-entry math. */
class SectionIndexTest {
    @Test
    fun decodesTheEntriesAndTheHaptic() {
        val request = SectionIndexRequest.decode(
            """{"label":"Jump to a letter","haptic":"selection","entries":[{"title":"A","live":true},{"title":"B"},{"title":"#","label":"Other","live":true}],"extra":1}"""
        )!!

        assertEquals("selection", request.haptic)
        assertEquals(listOf(true, false, true), request.entries.map { it.live })
        assertEquals("Other", request.entries[2].spoken)
        assertEquals("A", request.entries[0].spoken)
    }

    @Test
    fun anUnreadableMessageIsNull() {
        assertNull(SectionIndexRequest.decode("""{"entries":"nope"}"""))
    }

    @Test
    fun entryAtSpreadsRowsEvenlyAndClamps() {
        assertEquals(0, SectionIndexMath.entryAt(0f, 100f, 4))
        assertEquals(1, SectionIndexMath.entryAt(49f, 100f, 4))
        assertEquals(0, SectionIndexMath.entryAt(-10f, 100f, 4))
        assertEquals(3, SectionIndexMath.entryAt(500f, 100f, 4))
        assertNull(SectionIndexMath.entryAt(10f, 100f, 0))
    }

    @Test
    fun nearestLivePrefersBeforeThenAfter() {
        assertEquals(0, SectionIndexMath.nearestLive(2, listOf(true, false, false, true)))
        assertEquals(2, SectionIndexMath.nearestLive(1, listOf(false, false, true)))
        assertNull(SectionIndexMath.nearestLive(1, listOf(false, false)))
    }

    @Test
    fun stepMovesThroughTheLiveEntriesOnly() {
        val live = listOf(true, false, true, true)
        assertEquals(0, SectionIndexMath.step(null, 1, live))
        assertEquals(3, SectionIndexMath.step(null, -1, live))
        assertEquals(2, SectionIndexMath.step(0, 1, live))
        assertEquals(3, SectionIndexMath.step(3, 1, live))
        assertNull(SectionIndexMath.step(null, 1, listOf(false)))
    }
}
