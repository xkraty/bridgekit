package dev.bridgekit

import android.view.HapticFeedbackConstants
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HapticsTest {
    @Test
    fun mapsEveryTypeOnAndroid11AndLater() {
        assertEquals(HapticFeedbackConstants.CONFIRM, Haptics.constant("success", 30))
        assertEquals(HapticFeedbackConstants.REJECT, Haptics.constant("warning", 30))
        assertEquals(HapticFeedbackConstants.REJECT, Haptics.constant("error", 34))
        assertEquals(HapticFeedbackConstants.CLOCK_TICK, Haptics.constant("selection", 30))
        assertEquals(HapticFeedbackConstants.KEYBOARD_TAP, Haptics.constant("light", 30))
        assertEquals(HapticFeedbackConstants.VIRTUAL_KEY, Haptics.constant("medium", 30))
        assertEquals(HapticFeedbackConstants.LONG_PRESS, Haptics.constant("heavy", 30))
    }

    @Test
    fun beforeAndroid11ConfirmAndRejectFallBack() {
        assertEquals(HapticFeedbackConstants.VIRTUAL_KEY, Haptics.constant("success", 29))
        assertEquals(HapticFeedbackConstants.LONG_PRESS, Haptics.constant("error", 28))
    }

    @Test
    fun anUnknownTypePlaysNothing() {
        assertNull(Haptics.constant("rumble", 34))
    }
}
