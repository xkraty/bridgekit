package dev.bridgekit

import android.util.Log
import androidx.appcompat.widget.Toolbar
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "subtitle": a line under the toolbar's title. The web
 * half is bridgekit--subtitle (rendered by Bridgekit::Subtitle); contract in
 * docs/components/subtitle.md.
 *
 * Web → native:
 *   "connect"    { subtitle }
 *   "disconnect" the subtitle goes
 * No reply.
 *
 * Toolbar.subtitle. A subtitle doesn't outlive the page that sent it, even
 * without a "disconnect" (see [ShownPage]), and "disconnect" leaves a
 * subtitle the app set itself.
 */
class SubtitleComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: String? = null
    private var toolbar: Toolbar? = null
    private val page = ShownPage("bridgekit--subtitle")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> SubtitleRequest.decode(message.jsonData)?.let { show(it.subtitle, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown subtitle event: ${message.event}")
        }
    }

    private fun show(subtitle: String, url: String?) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        toolbar.subtitle = subtitle
        this.toolbar = toolbar
        shown = subtitle
        page.shown(url)
    }

    private fun remove() {
        toolbar?.let { if (it.subtitle?.toString() == shown) it.subtitle = null }
        toolbar = null
        shown = null
        page.removed()
    }
}

@Serializable
internal data class SubtitleRequest(val subtitle: String) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "subtitle")
    }
}
