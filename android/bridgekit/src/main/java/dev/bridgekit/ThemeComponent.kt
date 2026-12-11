package dev.bridgekit

import android.util.Log
import androidx.appcompat.app.AppCompatDelegate
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "theme": forces light or dark mode from the page. The
 * web half is bridgekit--theme; contract in docs/components/theme.md. Based
 * on the theme component of joemasilotti/bridge-components (MIT, see
 * THIRD_PARTY_NOTICES.md).
 *
 * Web → native:
 *   "connect"  { theme: "light" | "dark" | "" }  "" follows the system
 *
 * AppCompatDelegate.setDefaultNightMode, which recreates the activities; a
 * change is posted as BridgekitEvent.ThemeChanged (the night mode).
 */
class ThemeComponent(
    name: String,
    bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        if (message.event != "connect") {
            Log.w(TAG, "Unknown theme event: ${message.event}")
            return
        }
        val mode = Theme.mode(ThemeRequest.decode(message.jsonData)?.theme)
        if (AppCompatDelegate.getDefaultNightMode() != mode) {
            AppCompatDelegate.setDefaultNightMode(mode)
            Bridgekit.post(BridgekitEvent.ThemeChanged, mode)
        }
    }
}

internal object Theme {
    fun mode(theme: String?): Int = when (theme) {
        "light" -> AppCompatDelegate.MODE_NIGHT_NO
        "dark" -> AppCompatDelegate.MODE_NIGHT_YES
        else -> AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM
    }
}

/** theme's "connect". */
@Serializable
internal data class ThemeRequest(val theme: String? = null) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "theme")
    }
}
