package dev.bridgekit

import android.util.Log
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "keyboard", which does nothing: the web half turns off
 * iOS's input accessory toolbar (↑ ↓ Done), and Android draws no such
 * toolbar. Registered so the web half loads in both apps alike; contract in
 * docs/components/keyboard.md.
 *
 * Web → native:
 *   "connect"    { toolbar: false }
 *   "disconnect"
 */
class KeyboardComponent(
    name: String,
    bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect", "disconnect" -> Unit
            else -> Log.w(TAG, "Unknown keyboard event: ${message.event}")
        }
    }
}
