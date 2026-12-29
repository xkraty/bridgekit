package dev.bridgekit

import android.content.Context
import android.graphics.Color
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import com.google.android.material.tabs.TabLayout
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "segments-bar": up to five sections as Material tabs
 * right under the toolbar, whose title stays. The web half is
 * bridgekit--segments-bar (rendered by Bridgekit::SegmentsBar); contract in
 * docs/components/segments-bar.md.
 *
 * Web → native:
 *   "connect"    { title?, items: [{ title, androidIcon?, selected }] }  (≤ 5)
 *   "disconnect" take the tabs off
 * Native → web, as the reply to "connect":
 *   { index }    the tapped tab; the web clicks its element
 *
 * The tabs go after the toolbar in the AppBarLayout around it (or any
 * vertical LinearLayout), so the page starts under them. Needs a Material
 * Components (or Material 3) app theme. When only the selection changes the
 * tabs stay and move their indicator, and they don't outlive the page that
 * sent them (see [ShownPage]).
 */
class SegmentsBarComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: Picker? = null
    private var tabs: TabLayout? = null
    private var selecting = false
    private val page = ShownPage("bridgekit--segments-bar")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> Picker.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown segments-bar event: ${message.event}")
        }
    }

    private fun show(picker: Picker, url: String?) {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        val (bar, after) = SegmentsBar.place(toolbar) ?: run {
            Log.w(TAG, "segments-bar needs the toolbar in an AppBarLayout or a vertical LinearLayout")
            return
        }

        val current = tabs
        if (current?.parent === bar && shown?.let { SegmentsBar.sameSegments(it, picker) } == true) {
            select(current, picker)
        } else {
            remove()
            val tabs = SegmentsBar.tabs(toolbar.context, picker) { index ->
                if (!selecting) replyTo("connect", Picker.selection(index))
            }
            bar.addView(tabs, bar.indexOfChild(after) + 1, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            this.tabs = tabs
        }
        shown = picker
        page.shown(url)
    }

    private fun select(tabs: TabLayout, picker: Picker) {
        selecting = true
        tabs.selectTab(tabs.getTabAt(SegmentsBar.selectedIndex(picker)))
        selecting = false
    }

    private fun remove() {
        tabs?.let { (it.parent as? ViewGroup)?.removeView(it) }
        tabs = null
        shown = null
        page.removed()
    }
}

internal object SegmentsBar {
    const val LIMIT = 5

    fun visible(items: List<Picker.Item>): List<Picker.Item> {
        if (items.size > LIMIT) Log.w(TAG, "segments-bar takes up to $LIMIT items, got ${items.size}; showing the first $LIMIT")
        return items.take(LIMIT)
    }

    /** -1 when nothing (shown) is selected. */
    fun selectedIndex(picker: Picker): Int = picker.items.take(LIMIT).indexOfFirst { it.selected }

    /** Whether two pickers differ at most in what is selected. */
    fun sameSegments(one: Picker, other: Picker): Boolean =
        one.title == other.title &&
            one.items.map { it.title to it.androidIcon } == other.items.map { it.title to it.androidIcon }

    /** The layout that stacks the toolbar, and its child the tabs go after. */
    fun place(toolbar: View): Pair<LinearLayout, View>? {
        var child = toolbar
        while (true) {
            val parent = child.parent as? ViewGroup ?: return null
            if (parent is LinearLayout && parent.orientation == LinearLayout.VERTICAL) return parent to child
            child = parent
        }
    }

    fun tabs(context: Context, picker: Picker, onSelect: (Int) -> Unit): TabLayout {
        val tabs = TabLayout(context).apply {
            tabMode = TabLayout.MODE_FIXED
            tabGravity = TabLayout.GRAVITY_FILL
            isInlineLabel = true
            contentDescription = picker.title
            setBackgroundColor(Color.TRANSPARENT) // the app bar's own shows
        }
        visible(picker.items).forEach { item ->
            tabs.addTab(tabs.newTab().setText(item.title).setIcon(Bridgekit.icon(context, item.androidIcon)), item.selected)
        }
        // Added after the initial selection, so only a tap replies.
        tabs.addOnTabSelectedListener(object : TabLayout.OnTabSelectedListener {
            override fun onTabSelected(tab: TabLayout.Tab) = onSelect(tab.position)
            override fun onTabUnselected(tab: TabLayout.Tab) = Unit
            override fun onTabReselected(tab: TabLayout.Tab) = Unit
        })
        return tabs
    }
}
