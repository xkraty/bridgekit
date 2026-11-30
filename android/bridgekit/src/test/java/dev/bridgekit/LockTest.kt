package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LockTest {
    @Test
    fun locksAfterTheDelayOrWhenTheClockWentBack() {
        assertFalse(LockPolicy.shouldLock(true, since = 1_000, now = 60_999, afterMillis = 60_000))
        assertTrue(LockPolicy.shouldLock(true, since = 1_000, now = 61_000, afterMillis = 60_000))
        assertTrue(LockPolicy.shouldLock(true, since = 1_000, now = 1_001, afterMillis = 0))
        assertTrue(LockPolicy.shouldLock(true, since = 1_000, now = 500, afterMillis = 60_000))
        assertFalse(LockPolicy.shouldLock(false, since = 1_000, now = 9_000_000, afterMillis = 60_000))
    }

    @Test
    fun aRequestTrimsItsStringsKeepsBlanksOutAndClampsTheDelay() {
        val merged = LockSettings().merge(LockRequest(title = " Desbloquear ", button = "  ", after = 7200.0))

        assertEquals(LockSettings(enabled = false, title = "Desbloquear", button = "Unlock", after = 3600.0), merged)
        assertEquals(0.0, merged.merge(LockRequest(after = -3.0)).after, 0.0)
        assertEquals(3_600_000L, merged.afterMillis)
    }

    @Test
    fun theStoredSettingsSurviveAndAnUnreadableValueIsTheDefault() {
        val settings = LockSettings(enabled = true, title = "Unlock Example", button = "Try again", after = 120.0)

        assertEquals(settings, LockSettings.decode(settings.toJson()))
        assertEquals(LockSettings(), LockSettings.decode(null))
        assertEquals(LockSettings(), LockSettings.decode("not json"))
    }

    @Test
    fun readsTheMessagesAndWritesTheReply() {
        assertEquals(LockRequest(title = "Unlock Example", after = 60.0), LockRequest.decode("""{"title":"Unlock Example","after":60}"""))
        assertEquals(LockRequest(), LockRequest.decode("{}"))
        assertEquals("""{"available":true,"kind":"fingerprint","enabled":true,"after":60}""",
            LockStatus(true, "fingerprint", true, 60).toJson())
    }

    @Test
    fun theKindFollowsTheHardware() {
        assertEquals("fingerprint", LockCapability.kind(enrolled = true, fingerprint = true, face = false))
        assertEquals("face", LockCapability.kind(enrolled = true, fingerprint = false, face = true))
        assertEquals("biometrics", LockCapability.kind(enrolled = true, fingerprint = true, face = true))
        assertEquals("passcode", LockCapability.kind(enrolled = false, fingerprint = true, face = false))
    }

    @Test
    fun launchingLocksOnlyWhenItsOn() {
        assertFalse(LockState().apply { launched(false) }.locked)

        val state = LockState().apply { launched(true) }
        assertTrue(state.locked)
        assertEquals(LockState.Screen.LOCK_AND_PROMPT, state.activated())
    }

    @Test
    fun aShortTripOutDoesntLockALongOneDoes() {
        val state = LockState()

        state.left(enabled = true, now = 0)
        state.returned(enabled = true, afterMillis = 60_000, now = 30_000)
        assertFalse(state.locked)
        assertEquals(LockState.Screen.PAGE, state.activated())

        state.left(enabled = true, now = 100_000)
        state.returned(enabled = true, afterMillis = 60_000, now = 161_000)
        assertTrue(state.locked)
    }

    @Test
    fun itPromptsOnceAReturnAndAfterACancelWaitsForTheButton() {
        val state = LockState().apply { launched(true) }

        assertEquals(LockState.Screen.LOCK_AND_PROMPT, state.activated())
        assertTrue(state.beginAuthentication())
        assertEquals(LockState.Screen.LOCK, state.activated())
        assertFalse(state.beginAuthentication())
        state.endAuthentication(unlocked = false)

        assertTrue(state.locked)
        assertEquals(LockState.Screen.LOCK, state.activated())

        assertTrue(state.beginAuthentication())
        state.endAuthentication(unlocked = true)
        assertFalse(state.locked)
        assertEquals(LockState.Screen.PAGE, state.activated())
    }

    @Test
    fun aReturnAfterACancelPromptsAgainHoweverShortTheTrip() {
        val state = LockState().apply { launched(true) }
        state.activated()
        state.beginAuthentication()
        state.endAuthentication(unlocked = false)
        assertEquals(LockState.Screen.LOCK, state.activated())

        state.left(enabled = true, now = 0)
        state.returned(enabled = true, afterMillis = 60_000, now = 2_000)

        assertEquals(LockState.Screen.LOCK_AND_PROMPT, state.activated())
    }

    @Test
    fun theSystemPromptDoesntCountAsLeaving() {
        val state = LockState().apply { launched(true) }
        state.activated()
        state.beginAuthentication()

        // The PIN screen is another app's activity: the process stops and starts.
        state.left(enabled = true, now = 0)
        state.returned(enabled = true, afterMillis = 0, now = 5_000)
        state.endAuthentication(unlocked = true)

        assertFalse(state.locked)
    }

    @Test
    fun aPromptWhoseActivityWentAwayAsksAgainOnTheNextOne() {
        val state = LockState().apply { launched(true) }
        state.activated()
        state.beginAuthentication()

        state.abandonAuthentication()

        assertFalse(state.authenticating)
        assertEquals(LockState.Screen.LOCK_AND_PROMPT, state.activated())
    }
}
