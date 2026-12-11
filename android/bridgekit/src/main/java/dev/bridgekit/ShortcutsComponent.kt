package dev.bridgekit

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "shortcuts": the app icon's shortcuts (a long press
 * on the launcher), set from the page. The web half is
 * bridgekit--shortcuts (rendered by Bridgekit::Shortcuts); contract in
 * docs/components/shortcuts.md.
 *
 * Web → native:
 *   "set"  { items: [{ title, url, subtitle?, icon? }] }  at most 4; [] clears
 * No reply.
 *
 * Dynamic shortcuts that start the app's launcher activity with the URL;
 * the activity routes it:
 *
 *     ShortcutsComponent.url(intent)?.let { delegate.navigator.route(it) }
 *
 * in onCreate (after the navigator is ready) and onNewIntent. An icon is
 * a drawable the app ships, by name.
 */
class ShortcutsComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "set" -> Messages.decode(ShortcutsRequest.serializer(), message.jsonData, "shortcuts")?.let { set(it.items) }
            else -> Log.w(TAG, "Unknown shortcuts event: ${message.event}")
        }
    }

    private fun set(items: List<ShortcutsRequest.Item>) {
        val context = bridgeDelegate.destination.fragment.context ?: return
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        val shortcuts = Shortcuts.valid(items).mapIndexed { index, item ->
            ShortcutInfoCompat.Builder(context, "bridgekit-$index")
                .setShortLabel(item.title)
                .setLongLabel(item.subtitle?.takeIf { it.isNotBlank() } ?: item.title)
                .apply { icon(context, item.icon)?.let(::setIcon) }
                .setIntent(Intent(launch).setAction(Intent.ACTION_VIEW).setData(Uri.parse(item.url))
                    .putExtra(EXTRA_URL, item.url).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP))
                .setRank(index)
                .build()
        }
        val current = ShortcutManagerCompat.getDynamicShortcuts(context)
        if (Shortcuts.same(current.map { it.shortLabel.toString() to it.intent.getStringExtra(EXTRA_URL) },
                           shortcuts.map { it.shortLabel.toString() to it.intent.getStringExtra(EXTRA_URL) })) return
        ShortcutManagerCompat.setDynamicShortcuts(context, shortcuts)
    }

    private fun icon(context: Context, name: String?): IconCompat? {
        val id = name?.let { context.resources.getIdentifier(it.replace('-', '_'), "drawable", context.packageName) } ?: 0
        return if (id == 0) null else IconCompat.createWithResource(context, id)
    }

    companion object {
        const val EXTRA_URL = "dev.bridgekit.shortcut.url"

        /** The URL of a shortcut set by the page, or null for any other intent. */
        @JvmStatic fun url(intent: Intent?): String? = intent?.getStringExtra(EXTRA_URL)
    }
}

@Serializable
internal data class ShortcutsRequest(val items: List<Item> = emptyList()) {
    @Serializable
    data class Item(val title: String, val url: String, val subtitle: String? = null, val icon: String? = null)
}

internal object Shortcuts {
    fun valid(items: List<ShortcutsRequest.Item>) =
        items.filter { it.title.isNotBlank() && (it.url.startsWith("https://") || it.url.startsWith("http://")) }.take(4)

    fun same(left: List<Pair<String, String?>>, right: List<Pair<String, String?>>) = left == right
}
