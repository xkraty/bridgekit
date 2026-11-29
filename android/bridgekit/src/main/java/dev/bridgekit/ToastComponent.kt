package dev.bridgekit

import android.util.Log
import android.view.View
import android.view.ViewGroup
import androidx.core.view.children
import androidx.core.view.isVisible
import com.google.android.material.color.MaterialColors
import com.google.android.material.bottomnavigation.BottomNavigationView
import com.google.android.material.snackbar.Snackbar
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "toast": a short message, like a Rails flash. The web
 * half is bridgekit--toast (rendered by Bridgekit::Toast); contract in
 * docs/components/toast.md.
 *
 * Web → native:
 *   "show"  { message, style: "default" | "error", duration }  (seconds)
 * No reply.
 *
 * A Material Snackbar for `duration` (1–10 s), above bridgekit's FAB when
 * one shows, else above the bottom navigation when there is one. The error
 * style takes the theme's colorErrorContainer. TalkBack reads it out; a new
 * toast replaces the one showing.
 */
class ToastComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var current: Snackbar? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "show" -> ToastRequest.decode(message.jsonData)?.let(::show)
            else -> Log.w(TAG, "Unknown toast event: ${message.event}")
        }
    }

    private fun show(request: ToastRequest) {
        val view = bridgeDelegate.destination.hotwireView() ?: return
        current?.dismiss()
        current = Snackbar.make(view, request.message, Snackbar.LENGTH_SHORT).apply {
            duration = request.durationMillis
            anchorView = anchor(view)
            if (request.isError) {
                val context = view.context
                val error = MaterialColors.getColor(context, androidx.appcompat.R.attr.colorError, 0xFFB3261E.toInt())
                val onError = MaterialColors.getColor(context, com.google.android.material.R.attr.colorOnError, 0xFFFFFFFF.toInt())
                setBackgroundTint(MaterialColors.getColor(context, com.google.android.material.R.attr.colorErrorContainer, error))
                setTextColor(MaterialColors.getColor(context, com.google.android.material.R.attr.colorOnErrorContainer, onError))
            }
            show()
        }
    }

    /** bridgekit's FAB if it shows, else the app's bottom navigation. */
    private fun anchor(view: View): View? {
        view.findViewWithTag<View>(FAB_TAG)?.takeIf { it.isVisible }?.let { return it }
        val root = view.rootView as? ViewGroup ?: return null
        return find(root) { it is BottomNavigationView && it.isShown }
    }

    private fun find(group: ViewGroup, predicate: (View) -> Boolean): View? {
        for (child in group.children) {
            if (predicate(child)) return child
            if (child is ViewGroup) find(child, predicate)?.let { return it }
        }
        return null
    }
}
