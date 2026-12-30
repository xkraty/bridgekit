package dev.bridgekit

import android.util.Log
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The messages of toast, haptic, menu, nav-button, fab and tab-action, parsed with
 * kotlinx.serialization like [Picker], so the library works whatever
 * Hotwire.config.jsonConverter the app configured. See docs/components/.
 */
internal object Messages {
    val json = Json { ignoreUnknownKeys = true; coerceInputValues = true }

    fun <T> decode(serializer: KSerializer<T>, jsonData: String, what: String): T? = try {
        json.decodeFromString(serializer, jsonData)
    } catch (error: IllegalArgumentException) {
        Log.w(TAG, "Unreadable $what message: $jsonData", error)
        null
    }
}

/** toast's "show". */
@Serializable
internal data class ToastRequest(
    val message: String,
    val style: String = "default",
    val duration: Double = 4.0
) {
    val isError: Boolean get() = style == "error"

    /** The duration in ms, 1–10 s. */
    val durationMillis: Int get() = (duration.coerceIn(1.0, 10.0) * 1000).toInt()

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "toast")
    }
}

/** haptic's "play". */
@Serializable
internal data class HapticRequest(val type: String = "success") {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "haptic")
    }
}

/** menu's "show": the items, and where the anchor is on the page. */
@Serializable
internal data class MenuRequest(
    val title: String? = null,
    val items: List<Picker.Item> = emptyList(),
    val rect: Box = Box(),
    val scroll: Point = Point()
) {
    /** CSS px relative to the viewport. */
    @Serializable
    data class Box(val x: Float = 0f, val y: Float = 0f, val width: Float = 0f, val height: Float = 0f)

    @Serializable
    data class Point(val x: Float = 0f, val y: Float = 0f)

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "menu")
    }
}

/** nav-button's "connect". */
@Serializable
internal data class NavButtons(val buttons: List<Button> = emptyList()) {
    @Serializable
    data class Button(
        val title: String,
        val androidIcon: String? = null,
        val side: String = "right",
        val enabled: Boolean = true,
        /** On, among buttons that switch what the screen shows. */
        val selected: Boolean = false,
        val color: String? = null,
        /** A menu button's items; empty for a plain button. */
        val items: List<MenuItem> = emptyList()
    ) {
        val isLeft: Boolean get() = side == "left"
        val isMenu: Boolean get() = items.isNotEmpty()
    }

    @Serializable
    data class MenuItem(
        val title: String,
        val androidIcon: String? = null,
        val destructive: Boolean = false
    )

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "nav-button")

        /** The reply to "connect" for a menu button's chosen item. */
        fun choice(index: Int, item: Int): String = """{"index":$index,"item":$item}"""
    }
}

/** fab's and tab-action's "connect" (tab-action's iOS-only keys are ignored). */
@Serializable
internal data class FabRequest(
    val title: String,
    val androidIcon: String? = null,
    val extended: Boolean = false,
    val color: String? = null
) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "fab")
    }
}

/** toolbar's "connect". */
@Serializable
internal data class ToolbarRequest(
    val more: String = "More",
    val items: List<Item> = emptyList()
) {
    @Serializable
    data class Item(
        val title: String,
        val androidIcon: String? = null,
        val placement: String = "bar",
        val enabled: Boolean = true,
        val label: Boolean = false,
        val destructive: Boolean = false,
        val color: String? = null
    )

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "toolbar")
    }
}

/** logo's "connect". */
@Serializable
internal data class LogoRequest(
    val light: String,
    val dark: String? = null,
    val label: String? = null
) {
    /** The image for the theme: dark falls back to light. */
    fun url(dark: Boolean): String = if (dark) this.dark?.takeIf { it.isNotBlank() } ?: light else light

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "logo")
    }
}
