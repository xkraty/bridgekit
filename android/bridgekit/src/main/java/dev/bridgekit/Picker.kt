package dev.bridgekit

import android.util.Log
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The message title-menu and segments share: the web sends a title and the
 * items, and the reply is the index of the one chosen. The web then clicks
 * that item's element, so navigation, its Turbo action and authorisation all
 * stay on the server.
 *
 * Parsed here with kotlinx.serialization rather than through
 * Hotwire.config.jsonConverter, so the library works whatever converter the
 * app configured.
 */
@Serializable
internal data class Picker(
    /** The native control's label; null to keep the screen's own title. */
    val title: String? = null,
    val items: List<Item> = emptyList(),
    /** Where title-menu draws its control: "center" (the default) or "leading". Segments ignores it. */
    val placement: String = "center"
) {
    /** On the leading side of the bar; anything but "leading" is centred. */
    val leading: Boolean get() = placement == "leading"

    @Serializable
    data class Item(
        val title: String,
        val androidIcon: String? = null,
        val selected: Boolean = false,
        val destructive: Boolean = false,
        /** A quieter text after the title, in title-menu. */
        val detail: String? = null
    )

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun decode(jsonData: String): Picker? = try {
            json.decodeFromString(serializer(), jsonData)
        } catch (error: IllegalArgumentException) {
            Log.w(TAG, "Unreadable picker message: $jsonData", error)
            null
        }

        /** The reply to "connect". */
        fun selection(index: Int): String = """{"index":$index}"""
    }
}

internal const val TAG = "Bridgekit"
