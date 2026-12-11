package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PushTest {
    @Test
    fun beforeAndroid13NotificationsAreOnOrOff() {
        assertEquals("granted", Push.authorization(sdk = 32, enabled = true, permitted = false, asked = false))
        assertEquals("denied", Push.authorization(sdk = 32, enabled = false, permitted = false, asked = false))
    }

    @Test
    fun fromAndroid13ThePermissionDecides() {
        assertEquals("undetermined", Push.authorization(sdk = 34, enabled = false, permitted = false, asked = false))
        assertEquals("denied", Push.authorization(sdk = 34, enabled = false, permitted = false, asked = true))
        assertEquals("granted", Push.authorization(sdk = 34, enabled = true, permitted = true, asked = true))
        // Allowed, then turned off in Settings.
        assertEquals("denied", Push.authorization(sdk = 34, enabled = false, permitted = true, asked = true))
    }

    @Test
    fun theDeviceIsItsMakerAndModelOnce() {
        assertEquals("Google Pixel 9", Push.deviceName("google", "Pixel 9"))
        assertEquals("Xiaomi Redmi Note 13", Push.deviceName("Xiaomi", "Xiaomi Redmi Note 13"))
        assertEquals("SM-S928B", Push.deviceName("", "SM-S928B"))
    }

    @Test
    fun theReplyLeavesOutAMissingToken() {
        assertEquals("""{"authorization":"denied","platform":"google","device":"Pixel"}""",
                     Push.Reply("denied", device = "Pixel").toJson())
        assertEquals("""{"authorization":"granted","platform":"google","device":"Pixel","token":"f1"}""",
                     Push.Reply("granted", device = "Pixel", token = "f1").toJson())
    }

    @Test
    fun decodesABadge() {
        assertEquals(PushBadge(3), PushBadge.decode("""{"count":3}"""))
        assertNull(PushBadge.decode("{}"))
    }
}
