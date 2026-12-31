package dev.bridgekit

import android.content.Context
import android.content.Intent
import android.graphics.drawable.Drawable
import androidx.appcompat.content.res.AppCompatResources
import androidx.core.content.ContextCompat
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeComponentFactory
import dev.hotwire.navigation.destinations.HotwireDestination
import java.net.URI

/**
 * bridgekit's native components for Android, registered in one line next to
 * the app's own:
 *
 * ```
 * Hotwire.registerBridgeComponents(
 *     *Bridgekit.components.toTypedArray(),
 *     BridgeComponentFactory("authentication", ::AuthenticationComponent)
 * )
 * ```
 *
 * Each component's web half is a Stimulus controller in the bridgekit gem;
 * the messages they exchange are in docs/components/ in this repository.
 */
object Bridgekit {
    /** The same string as the gem's and the Swift package's: one tag is one message protocol. */
    const val VERSION = "0.19.0"

    /** Every component in the library, under the names the web halves use. */
    val components: List<BridgeComponentFactory<HotwireDestination, BridgeComponent<HotwireDestination>>> = listOf(
        BridgeComponentFactory("title-menu", ::TitleMenuComponent),
        BridgeComponentFactory("segments", ::SegmentsComponent),
        BridgeComponentFactory("segments-bar", ::SegmentsBarComponent),
        BridgeComponentFactory("confirm", ::ConfirmComponent),
        BridgeComponentFactory("contact-picker", ::ContactPickerComponent),
        BridgeComponentFactory("contacts", ::ContactsComponent),
        BridgeComponentFactory("toast", ::ToastComponent),
        BridgeComponentFactory("haptic", ::HapticComponent),
        BridgeComponentFactory("menu", ::MenuComponent),
        BridgeComponentFactory("nav-button", ::NavButtonComponent),
        BridgeComponentFactory("fab", ::FabComponent),
        // The round button beside iOS 26's tab bar; a FAB on Android.
        BridgeComponentFactory("tab-action", ::FabComponent),
        BridgeComponentFactory("review", ::ReviewComponent),
        BridgeComponentFactory("keyboard", ::KeyboardComponent),
        BridgeComponentFactory("logo", ::LogoComponent),
        BridgeComponentFactory("lock", ::LockComponent),
        BridgeComponentFactory("toolbar", ::ToolbarComponent),
        BridgeComponentFactory("search", ::SearchComponent),
        BridgeComponentFactory("share", ::ShareComponent),
        BridgeComponentFactory("theme", ::ThemeComponent),
        BridgeComponentFactory("push", ::PushComponent),
        BridgeComponentFactory("permissions", ::PermissionsComponent),
        BridgeComponentFactory("scan", ::ScanComponent),
        BridgeComponentFactory("sign-in", ::SignInComponent),
        BridgeComponentFactory("verify", ::VerifyComponent),
        BridgeComponentFactory("date-picker", ::DatePickerComponent),
        BridgeComponentFactory("autocomplete", ::AutocompleteComponent),
        BridgeComponentFactory("add-contact", ::AddContactComponent),
        BridgeComponentFactory("save-contact", ::SaveContactComponent),
        BridgeComponentFactory("document-scan", ::DocumentScanComponent),
        BridgeComponentFactory("location", ::LocationComponent),
        BridgeComponentFactory("maps", ::MapsComponent),
        BridgeComponentFactory("preview", ::PreviewComponent),
        BridgeComponentFactory("shortcuts", ::ShortcutsComponent),
        BridgeComponentFactory("app-update", ::AppUpdateComponent),
        BridgeComponentFactory("calendar-event", ::CalendarEventComponent),
        BridgeComponentFactory("subtitle", ::SubtitleComponent),
        BridgeComponentFactory("tab-badge", ::TabBadgeComponent),
        BridgeComponentFactory("tabs", ::TabsComponent),
        BridgeComponentFactory("section-index", ::SectionIndexComponent),
        BridgeComponentFactory("pager", ::PagerComponent),
        BridgeComponentFactory("stripe-link", ::StripeLinkComponent)
    )

    /** The channel between the app's native code and the components: docs/events.md. */
    @JvmField val events = BridgekitEvents()

    /** `Bridgekit.events.post`. */
    fun <T> post(event: BridgekitEvent<T>, value: T, once: Boolean = false) = events.post(event, value, once)

    /** `Bridgekit.events.observe`. */
    fun <T> observe(event: BridgekitEvent<T>, replay: Boolean = false, handler: (T) -> Unit) =
        events.observe(event, replay, handler)

    /**
     * Call from the activity's onCreate and onNewIntent with its intent: a
     * notification tapped while the app was in the background opens it with
     * the message's data as extras. Posts the URL under [key] ("url") as
     * [BridgekitEvent.NotificationUrl], resolved against [base] when
     * relative, and removes the extra so a recreated activity doesn't route
     * it twice. Returns whether there was one.
     */
    @JvmStatic
    @JvmOverloads
    fun notificationOpened(intent: Intent?, key: String = "url", base: String? = null): Boolean {
        val url = notificationUrl(intent?.getStringExtra(key), base) ?: return false
        intent?.removeExtra(key)
        post(BridgekitEvent.NotificationUrl, url, once = true)
        return true
    }

    /** A notification's URL made absolute against [base]; null when blank or unreadable. */
    internal fun notificationUrl(value: String?, base: String? = null): String? {
        val text = value?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        return try {
            if (base == null) URI(text).toString() else URI(base).resolve(text).toString()
        } catch (error: Exception) {
            null
        }
    }

    /**
     * Tells the permissions component the app showed its own prompt for
     * [permission] (Manifest.permission.CAMERA, say), so a refusal there
     * reads "denied" rather than "undetermined". bridgekit's own prompts
     * (push, contacts) are remembered without it.
     */
    @JvmStatic
    fun permissionAsked(context: Context, permission: String) = Permissions.noteAsked(context, permission)

    /**
     * The app-wide colour of bridgekit's buttons (nav-button, toolbar, fab)
     * where the page gives none. Null: the app's `bridgekit_tint` colour
     * resource if it has one, else the theme's colours.
     */
    @JvmStatic var tint: Int? = null

    /**
     * A page's colour: "#RGB", "#RRGGBB" or "#RRGGBBAA" (as on the web, alpha
     * last), or the name of a colour resource the app ships. Null for no
     * name, or one that is neither.
     */
    fun color(context: Context, name: String?): Int? {
        val value = name?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        if (value.startsWith("#")) return hexColor(value.drop(1))
        val id = context.resources.getIdentifier(resourceName(value), "color", context.packageName)
        return if (id == 0) null else ContextCompat.getColor(context, id)
    }

    /** The colour a button is drawn in: the page's, else the app's, else null for the theme's. */
    internal fun tint(context: Context, name: String?): Int? =
        color(context, name) ?: tint ?: color(context, "bridgekit_tint")

    /** "RGB", "RRGGBB" or "RRGGBBAA" as an Android ARGB colour. */
    internal fun hexColor(hex: String): Int? {
        val digits = if (hex.length == 3) hex.map { "$it$it" }.joinToString("") else hex
        if (digits.length != 6 && digits.length != 8) return null
        val value = digits.toLongOrNull(16) ?: return null
        val rgba = if (digits.length == 6) (value shl 8) or 0xff else value
        val alpha = rgba and 0xff
        return ((alpha shl 24) or (rgba shr 8)).toInt()
    }

    /**
     * The icon rule every component shares: a drawable the app ships (its
     * own, or one a library merged into it) wins over the platform's
     * android.R.drawable of the same name. Null for no name or an unknown one.
     *
     * Android has no system set of Material Symbols at runtime, so Material
     * icons come into the app as vector drawables (Android Studio's Vector
     * Asset tool) under the name the page uses.
     */
    fun icon(context: Context, name: String?): Drawable? {
        val resource = resourceName(name) ?: return null
        val resources = context.resources
        val id = sequenceOf(context.packageName, "android")
            .map { resources.getIdentifier(resource, "drawable", it) }
            .firstOrNull { it != 0 } ?: return null
        return AppCompatResources.getDrawable(context, id)
    }

    /**
     * What a page's icon name is called as an Android resource: lower case,
     * with dots and dashes as underscores ("chacho-mark" → "chacho_mark").
     */
    internal fun resourceName(name: String?): String? =
        name?.trim()?.takeIf { it.isNotEmpty() }?.lowercase()?.replace('.', '_')?.replace('-', '_')
}
