package dev.bridgekit

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** app-update's alert message and when it asks. */
class AppUpdateTest {
    @After
    fun reset() {
        AppVersion.Asking.showing = false
        AppVersion.Asking.postponed = false
    }

    @Test
    fun decodesTheAlert() {
        val alert = AppVersion.Alert.decode(
            """{"title":"Update available","update":"Update","later":"Later","required":false,"appStoreId":"1"}"""
        )!!
        assertEquals("Update available", alert.title)
        assertEquals("", alert.message)
        assertFalse(alert.required)
    }

    @Test
    fun anAlertNeedsItsButtons() {
        assertNull(AppVersion.Alert.decode("""{"title":"Update","later":"Later"}"""))
        assertNull(AppVersion.Alert.decode("""{"title":"Update","update":"Update"}"""))
        assertEquals(true, AppVersion.Alert.decode("""{"title":"Update","update":"Update","required":true}""")?.required)
        assertNull(AppVersion.Alert.decode("not json"))
    }

    @Test
    fun laterHoldsTheAlertOffUnlessRequired() {
        assertTrue(AppVersion.Asking.shouldAsk(required = false))
        AppVersion.Asking.postponed = true
        assertFalse(AppVersion.Asking.shouldAsk(required = false))
        assertTrue(AppVersion.Asking.shouldAsk(required = true))
        AppVersion.Asking.showing = true
        assertFalse(AppVersion.Asking.shouldAsk(required = true))
    }

    @Test
    fun repliesWithTheAction() {
        assertEquals("""{"action":"later"}""", AppVersion.AlertReply("later").toJson())
    }
}
