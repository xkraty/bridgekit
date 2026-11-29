package dev.bridgekit

import android.os.Build
import android.util.Log
import android.view.HapticFeedbackConstants
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "haptic": plays a haptic the page asks for. The web
 * half is bridgekit--haptic (rendered by Bridgekit::Haptic); contract in
 * docs/components/haptic.md.
 *
 * Web → native:
 *   "play"  { type: "success" | "warning" | "error" | "selection" | "light" | "medium" | "heavy" }
 * No reply.
 *
 * View.performHapticFeedback on the web view: no VIBRATE permission, and
 * nothing when the person turned touch feedback off. See [Haptics] for the
 * constants; Android has no separate warning.
 */
class HapticComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "play" -> HapticRequest.decode(message.jsonData)?.let { request ->
                val constant = Haptics.constant(request.type, Build.VERSION.SDK_INT) ?: return
                bridgeDelegate.destination.navigator.session.webView.performHapticFeedback(constant)
            }
            else -> Log.w(TAG, "Unknown haptic event: ${message.event}")
        }
    }
}

internal object Haptics {
    /** The HapticFeedbackConstants for a type on an SDK level, or null for an unknown type. */
    fun constant(type: String, sdk: Int): Int? {
        val modern = sdk >= Build.VERSION_CODES.R
        return when (type) {
            "success" -> if (modern) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY
            "warning", "error" -> if (modern) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS
            "selection" -> HapticFeedbackConstants.CLOCK_TICK
            "light" -> HapticFeedbackConstants.KEYBOARD_TAP
            "medium" -> HapticFeedbackConstants.VIRTUAL_KEY
            "heavy" -> HapticFeedbackConstants.LONG_PRESS
            else -> null
        }
    }
}
