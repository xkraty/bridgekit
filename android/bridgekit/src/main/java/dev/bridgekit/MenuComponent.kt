package dev.bridgekit

import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.util.Log
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import androidx.appcompat.widget.PopupMenu
import com.google.android.material.color.MaterialColors
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * The native half of "menu": a native menu that opens from an element of
 * the page. The web half is bridgekit--menu (rendered by Bridgekit::Menu);
 * contract in docs/components/menu.md.
 *
 * Web → native:
 *   "show"  { title?, items: [{ title, androidIcon?, selected, destructive? }],
 *             rect: { x, y, width, height }, scroll: { x, y } }
 *           rect is the anchor's box in CSS px relative to the viewport
 * Native → web, as the reply to that "show":
 *   { index }  the chosen item; the web clicks its element. Nothing when
 *              the menu is dismissed.
 *
 * A PopupMenu anchored to an empty view placed over the element (rect ×
 * density, offset by the web view's place in the screen), removed when the
 * menu closes. Icons, the selected item checked and destructive items in
 * colorError, as in title-menu. PopupMenu has no header, so title isn't
 * shown.
 */
class MenuComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var popup: PopupMenu? = null
    private var anchor: View? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "show" -> MenuRequest.decode(message.jsonData)?.let { show(it, message) }
            else -> Log.w(TAG, "Unknown menu event: ${message.event}")
        }
    }

    private fun show(request: MenuRequest, message: Message) {
        val host = bridgeDelegate.destination.hotwireView() ?: return
        val webView = bridgeDelegate.destination.navigator.session.webView
        close()

        val hostLocation = IntArray(2).also(host::getLocationInWindow)
        val webLocation = IntArray(2).also(webView::getLocationInWindow)
        val frame = MenuFrame.of(
            request.rect, host.resources.displayMetrics.density,
            offsetX = webLocation[0] - hostLocation[0], offsetY = webLocation[1] - hostLocation[1]
        )
        val anchor = View(host.context).apply {
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        host.addView(anchor, FrameLayout.LayoutParams(frame.width, frame.height).apply {
            leftMargin = frame.left
            topMargin = frame.top
        })
        this.anchor = anchor

        // Laid out first, or the popup anchors to (0, 0).
        anchor.post {
            if (anchor.parent == null) return@post
            popup = PopupMenu(host.context, anchor, Gravity.END).apply {
                setForceShowIcon(true)
                request.items.forEachIndexed { index, item ->
                    menu.add(GROUP, index, index, label(anchor, item)).apply {
                        icon = Bridgekit.icon(host.context, item.androidIcon)
                        isCheckable = item.selected
                        isChecked = item.selected
                    }
                }
                setOnMenuItemClickListener { menuItem ->
                    replyWith(message.replacing(jsonData = Picker.selection(menuItem.itemId)))
                    true
                }
                setOnDismissListener { removeAnchor(anchor) }
                show()
            }
        }
    }

    private fun label(view: View, item: Picker.Item): CharSequence {
        if (!item.destructive) return item.title
        val color = MaterialColors.getColor(view, androidx.appcompat.R.attr.colorError)
        return SpannableString(item.title).apply {
            setSpan(ForegroundColorSpan(color), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
    }

    private fun close() {
        popup?.dismiss()
        popup = null
        anchor?.let(::removeAnchor)
    }

    private fun removeAnchor(view: View) {
        (view.parent as? android.view.ViewGroup)?.removeView(view)
        if (anchor === view) anchor = null
    }

    /** The screen stopped with the menu up: close it rather than leak it. */
    override fun onStop() {
        close()
    }

    private companion object {
        const val GROUP = 1
    }
}

/** Where the anchor view goes in the screen's HotwireView, in px. */
internal data class MenuFrame(val left: Int, val top: Int, val width: Int, val height: Int) {
    companion object {
        fun of(rect: MenuRequest.Box, density: Float, offsetX: Int = 0, offsetY: Int = 0) = MenuFrame(
            left = offsetX + (rect.x * density).roundToInt(),
            top = offsetY + (rect.y * density).roundToInt(),
            width = max((rect.width * density).roundToInt(), 1),
            height = max((rect.height * density).roundToInt(), 1)
        )
    }
}
