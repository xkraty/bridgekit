package dev.bridgekit

import android.graphics.Color
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.util.Log
import android.view.View
import android.widget.TextView
import androidx.appcompat.content.res.AppCompatResources
import androidx.appcompat.widget.PopupMenu
import androidx.core.graphics.drawable.DrawableCompat
import com.google.android.material.appbar.MaterialToolbar
import com.google.android.material.color.MaterialColors
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "title-menu": the toolbar title becomes a dropdown. The
 * web half is bridgekit--title-menu (rendered by Bridgekit::TitleMenu);
 * contract in docs/components/title-menu.md.
 *
 * Web → native:
 *   "connect"    { title?, placement?: "center" | "leading",
 *                  items: [{ title, detail?, androidIcon?, selected, destructive? }] }
 *   "disconnect" put the plain title back
 * Native → web, as the reply to "connect":
 *   { index }    the chosen item; the web clicks its element
 *
 * The toolbar's own title gets a drop-down arrow and opens a PopupMenu: the
 * selected item checked (single choice), destructive ones in the theme's
 * error colour, icons through [Bridgekit.icon]. The toolbar title sits on
 * the leading side unless the app centres it (MaterialToolbar's
 * titleCentered); "leading" un-centres it while the menu shows. A long
 * title ellipsizes, the arrow (a compound drawable) always shows. The page resends "connect"
 * on every load and every change, so showing the same menu twice is a no-op.
 * A menu doesn't outlive the page that sent it, even without a "disconnect"
 * (see [ShownPage]).
 */
class TitleMenuComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: Picker? = null
    private var titleView: TextView? = null
    /** The toolbar "leading" un-centred, to centre again on remove. */
    private var uncentred: MaterialToolbar? = null
    private val page = ShownPage("bridgekit--title-menu")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> Picker.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown title-menu event: ${message.event}")
        }
    }

    private fun show(picker: Picker, url: String?) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        if (picker == shown && titleView?.parent === toolbar) {
            page.shown(url)
            return
        }

        picker.title?.let { toolbar.title = it }
        val title = ToolbarTitle.find(toolbar) ?: return
        remove()

        if (picker.leading && toolbar is MaterialToolbar && toolbar.isTitleCentered) {
            toolbar.isTitleCentered = false
            uncentred = toolbar
        }

        val arrow = AppCompatResources.getDrawable(title.context, R.drawable.bridgekit_arrow_drop_down)?.mutate()
        arrow?.let { DrawableCompat.setTint(it, title.currentTextColor) }
        title.setCompoundDrawablesRelativeWithIntrinsicBounds(null, null, arrow, null)
        title.setOnClickListener { open(it, picker) }
        title.contentDescription = title.context.getString(R.string.bridgekit_title_menu_description, title.text)

        titleView = title
        shown = picker
        page.shown(url)
    }

    private fun open(anchor: View, picker: Picker) {
        val context = anchor.context
        PopupMenu(context, anchor).apply {
            setForceShowIcon(true)
            picker.items.forEachIndexed { index, item ->
                menu.add(GROUP, index, index, label(anchor, item)).apply {
                    icon = Bridgekit.icon(context, item.androidIcon)
                    isCheckable = true
                    isChecked = item.selected
                }
            }
            menu.setGroupCheckable(GROUP, true, true)
            setOnMenuItemClickListener { menuItem ->
                replyTo("connect", Picker.selection(menuItem.itemId))
                true
            }
            show()
        }
    }

    /** The title, and after it the detail, smaller: a popup menu's rows have one line. */
    private fun label(anchor: View, item: Picker.Item): CharSequence {
        val text = SpannableStringBuilder(item.title)
        if (item.destructive) {
            val color = MaterialColors.getColor(anchor, androidx.appcompat.R.attr.colorError)
            text.setSpan(ForegroundColorSpan(color), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        item.detail?.let {
            val start = text.length
            val color = MaterialColors.getColor(anchor, com.google.android.material.R.attr.colorOnSurfaceVariant, Color.GRAY)
            text.append("  ").append(it)
            text.setSpan(ForegroundColorSpan(color), start, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            text.setSpan(RelativeSizeSpan(0.8f), start, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        return text
    }

    private fun remove() {
        titleView?.apply {
            setCompoundDrawablesRelative(null, null, null, null)
            setOnClickListener(null)
            isClickable = false
            contentDescription = null
        }
        titleView = null
        uncentred?.isTitleCentered = true
        uncentred = null
        shown = null
        page.removed()
    }

    private companion object {
        const val GROUP = 1
    }
}
