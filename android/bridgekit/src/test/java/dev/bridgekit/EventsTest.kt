package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class EventsTest {
    private val events = BridgekitEvents { it() }

    @Test
    fun observersGetEachValueUntilCancelled() {
        val heard = mutableListOf<String>()
        val watching = events.observe(BridgekitEvent.PushToken) { heard += it }

        events.post(BridgekitEvent.PushToken, "a1")
        watching.cancel()
        events.post(BridgekitEvent.PushToken, "b2")

        assertEquals(listOf("a1"), heard)
        assertEquals("b2", events.last(BridgekitEvent.PushToken))
    }

    @Test
    fun replayGivesTheLastValueAtOnce() {
        events.post(BridgekitEvent.LockEnabled, true)
        val heard = mutableListOf<Boolean>()

        events.observe(BridgekitEvent.LockEnabled, replay = true) { heard += it }
        events.observe(BridgekitEvent.LockEnabled) { heard += !it }

        assertEquals(listOf(true), heard)
    }

    @Test
    fun eventsAreTheirNames() {
        assertEquals(BridgekitEvent<String>("push.token"), BridgekitEvent.PushToken)
        assertNull(events.last(BridgekitEvent<Int>("app.unknown")))
    }
}
