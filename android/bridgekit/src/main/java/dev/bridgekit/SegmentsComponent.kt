package dev.bridgekit

import android.content.Context
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.appcompat.widget.Toolbar
import com.google.android.material.button.MaterialButton
import com.google.android.material.button.MaterialButtonToggleGroup
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "segments": up to three segmented buttons in the
 * toolbar, in place of its title. The web half is bridgekit--segments
 * (rendered by Bridgekit::Segments); contract in docs/components/segments.md.
 *
 * Web → native:
 *   "connect"    { title?, items: [{ title, androidIcon?, selected }] }  (≤ 3)
 *   "disconnect" put the plain title back
 * Native → web, as the reply to "connect":
 *   { index }    the tapped segment; the web clicks its element, which is a
 *                link with data-turbo-action="replace": no back step
 *
 * A Material button toggle group (single selection, one always selected),
 * centred in the toolbar; the toolbar's own title is hidden meanwhile. Needs
 * a Material Components (or Material 3) app theme, like any MaterialButton.
 * Showing the same segments twice is a no-op, and segments don't outlive
 * the page that sent them, even without a "disconnect" (see [ShownPage]).
 */
class SegmentsComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: Picker? = null
    private var group: MaterialButtonToggleGroup? = null
    private var hiddenTitle: TextView? = null
    private val page = ShownPage("bridgekit--segments")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> Picker.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown segments event: ${message.event}")
        }
    }

    private fun show(picker: Picker, url: String?) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        if (picker == shown && group?.parent === toolbar) {
            page.shown(url)
            return
        }
        remove()

        // The title stays the screen's name for accessibility and the back
        // stack; only its view is hidden. Setting it first makes sure the
        // view exists, so a later setTitle from Hotwire can't show it again.
        if (toolbar.title.isNullOrEmpty()) picker.title?.let { toolbar.title = it }
        hiddenTitle = ToolbarTitle.find(toolbar)?.apply { visibility = View.GONE }

        val group = Segments.group(toolbar.context, picker) { index ->
            replyTo("connect", Picker.selection(index))
        }
        toolbar.addView(group, Toolbar.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        this.group = group
        shown = picker
        page.shown(url)
    }

    private fun remove() {
        group?.let { (it.parent as? ViewGroup)?.removeView(it) }
        hiddenTitle?.visibility = View.VISIBLE
        group = null
        hiddenTitle = null
        shown = null
        page.removed()
    }
}

internal object Segments {
    const val LIMIT = 3

    fun visible(items: List<Picker.Item>): List<Picker.Item> {
        if (items.size > LIMIT) Log.w(TAG, "segments takes up to $LIMIT items, got ${items.size}; showing the first $LIMIT")
        return items.take(LIMIT)
    }

    fun group(context: Context, picker: Picker, onSelect: (Int) -> Unit): MaterialButtonToggleGroup {
        val items = visible(picker.items)
        val group = MaterialButtonToggleGroup(context).apply {
            isSingleSelection = true
            isSelectionRequired = items.any { it.selected }
            contentDescription = picker.title
        }
        items.forEach { item ->
            val button = MaterialButton(context, null, com.google.android.material.R.attr.materialButtonOutlinedStyle).apply {
                id = View.generateViewId()
                text = item.title
                icon = Bridgekit.icon(context, item.androidIcon)
                isCheckable = true
            }
            group.addView(button)
            if (item.selected) group.check(button.id)
        }
        // Added after the initial check, so only a tap replies.
        group.addOnButtonCheckedListener { toggleGroup, checkedId, isChecked ->
            if (isChecked) onSelect(toggleGroup.indexOfChild(toggleGroup.findViewById(checkedId)))
        }
        return group
    }
}
