package dev.bridgekit

import android.content.Intent
import android.util.Log
import android.view.MenuItem
import androidx.appcompat.content.res.AppCompatResources
import androidx.appcompat.widget.Toolbar
import androidx.core.graphics.drawable.DrawableCompat
import com.google.android.material.color.MaterialColors
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "share": a share button in the toolbar, or the share
 * sheet on its own. The web half is bridgekit--share; contract in
 * docs/components/share.md. Based on the share component of
 * joemasilotti/bridge-components (MIT, see THIRD_PARTY_NOTICES.md).
 *
 * Web → native:
 *   "connect"     { url, color? }  a share button among the toolbar's actions
 *   "share"       { url }          the system chooser now, without a button
 *   "disconnect"  {}               the button goes
 *
 * A toolbar menu item, tinted like the toolbar's icons or the page's
 * color (else Bridgekit.tint / bridgekit_tint). It doesn't outlive the page
 * that asked for it (see [ShownPage]).
 */
class ShareComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: ShareRequest? = null
    private var toolbar: Toolbar? = null
    private val page = ShownPage("bridgekit--share")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> ShareRequest.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "share" -> ShareRequest.decode(message.jsonData)?.let { share(it.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown share event: ${message.event}")
        }
    }

    private fun show(request: ShareRequest, url: String?) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        if (request == shown && this.toolbar === toolbar && toolbar.menu.findItem(ITEM) != null) {
            page.shown(url)
            return
        }
        remove()

        val context = toolbar.context
        val tint = Bridgekit.tint(context, request.color)
            ?: MaterialColors.getColor(toolbar, androidx.appcompat.R.attr.colorControlNormal)
        toolbar.menu.add(GROUP, ITEM, ToolbarOrder.SHARE, context.getString(R.string.bridgekit_share)).apply {
            icon = AppCompatResources.getDrawable(context, R.drawable.bridgekit_share)?.mutate()?.also { DrawableCompat.setTint(it, tint) }
            setShowAsAction(MenuItem.SHOW_AS_ACTION_IF_ROOM)
            setOnMenuItemClickListener {
                shown?.let { share(it.url) }
                true
            }
        }
        this.toolbar = toolbar
        shown = request
        page.shown(url)
    }

    private fun share(url: String) {
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, url)
        }
        activity.startActivity(Intent.createChooser(intent, null))
    }

    private fun remove() {
        toolbar?.menu?.removeGroup(GROUP)
        toolbar = null
        shown = null
        page.removed()
    }

    private companion object {
        /** Apart from nav-button's group and the app's own. */
        const val GROUP = 0x0b1e
        const val ITEM = 0x0b1e
    }
}

/** share's "connect" and "share". */
@Serializable
internal data class ShareRequest(val url: String, val color: String? = null) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "share")
    }
}
