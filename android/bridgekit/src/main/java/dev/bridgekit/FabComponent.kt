package dev.bridgekit

import android.content.res.ColorStateList
import android.util.Log
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.google.android.material.floatingactionbutton.ExtendedFloatingActionButton
import com.google.android.material.floatingactionbutton.FloatingActionButton
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * The native half of "fab": the page's primary action as a floating action
 * button. The web half is bridgekit--fab (rendered by Bridgekit::Fab);
 * contract in docs/components/fab.md.
 *
 * Web → native:
 *   "connect"    { title, androidIcon?, extended }
 *   "disconnect" remove the button
 * Native → web, as the reply to "connect":
 *   {}           tapped; the web clicks its link or button
 *
 * A Material FloatingActionButton (an ExtendedFloatingActionButton with the
 * title when extended) at the bottom end of the screen's HotwireView, which
 * ends above the bottom navigation, 16 dp in, plus whatever part of the
 * system navigation bar overlaps it. It hides while the keyboard is up.
 * Needs a Material Components (or Material 3) app theme. Showing the same
 * button twice is a no-op, and it doesn't outlive the page that sent it
 * (see [ShownPage]).
 *
 * It is also "tab-action" (bridgekit--tab-action, docs/components/tab-action.md):
 * Android has no round button beside its bottom navigation, so the app's
 * special action is a FAB here. Its "connect" carries more keys (iosTint,
 * url…), which the decoder ignores.
 */
class FabComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var shown: FabRequest? = null
    private var button: View? = null
    private val page = ShownPage("bridgekit--$name")

    init {
        bridgeDelegate.destination.checkAfterEachVisit(page, ::remove)
    }

    override fun onReceive(message: Message) {
        when (message.event) {
            "connect" -> FabRequest.decode(message.jsonData)?.let { show(it, message.metadata?.url) }
            "disconnect" -> remove()
            else -> Log.w(TAG, "Unknown $name event: ${message.event}")
        }
    }

    private fun show(request: FabRequest, url: String?) {
        val host = bridgeDelegate.destination.hotwireView() ?: return
        if (request == shown && button?.parent === host) {
            page.shown(url)
            return
        }
        remove()

        val context = host.context
        val icon = Bridgekit.icon(context, request.androidIcon)
        val button: View = if (request.extended || icon == null) {
            ExtendedFloatingActionButton(context).apply {
                text = request.title
                this.icon = icon
            }
        } else {
            FloatingActionButton(context).apply {
                setImageDrawable(icon)
                contentDescription = request.title
            }
        }
        button.tag = FAB_TAG
        button.setOnClickListener { replyTo("connect") }
        // The fill; the icon and title keep the theme's colour on it.
        Bridgekit.tint(context, request.color)?.let { button.backgroundTintList = ColorStateList.valueOf(it) }

        val margin = (MARGIN_DP * context.resources.displayMetrics.density).roundToInt()
        // Right above the web view, under Hotwire's progress, screenshot and
        // error views: a failed visit's error covers it, and a transition's
        // screenshot doesn't show it twice.
        host.addView(button, Screen.aboveWebView(host), FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT).apply {
            gravity = Gravity.BOTTOM or Gravity.END
            marginEnd = margin
            bottomMargin = margin
        })
        ViewCompat.setOnApplyWindowInsetsListener(button) { view, insets ->
            val keyboard = insets.isVisible(WindowInsetsCompat.Type.ime())
            val bars = insets.getInsets(WindowInsetsCompat.Type.navigationBars())
            (view.layoutParams as? FrameLayout.LayoutParams)?.let { params ->
                params.bottomMargin = margin + FabInsets.overlap(bars.bottom, host)
                params.marginEnd = margin + bars.right
                view.layoutParams = params
            }
            setKeyboardUp(view, keyboard)
            insets
        }
        ViewCompat.requestApplyInsets(button)

        this.button = button
        shown = request
        page.shown(url)
    }

    private fun setKeyboardUp(view: View, up: Boolean) {
        when (view) {
            is FloatingActionButton -> if (up) view.hide() else view.show()
            is ExtendedFloatingActionButton -> if (up) view.hide() else view.show()
        }
    }

    private fun remove() {
        button?.let { (it.parent as? android.view.ViewGroup)?.removeView(it) }
        button = null
        shown = null
        page.removed()
    }

    private companion object {
        const val MARGIN_DP = 16
    }
}

internal object FabInsets {
    /**
     * How much of a bottom inset (the system navigation bar) covers [host]:
     * none when the bottom navigation already sits between them.
     */
    fun overlap(inset: Int, host: View): Int {
        val location = IntArray(2).also(host::getLocationInWindow)
        return overlap(inset, hostBottom = location[1] + host.height, windowHeight = host.rootView.height)
    }

    fun overlap(inset: Int, hostBottom: Int, windowHeight: Int): Int =
        max(0, inset - (windowHeight - hostBottom))
}
