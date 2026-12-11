package dev.bridgekit

import android.util.Log
import android.view.View
import android.view.ViewGroup
import androidx.core.view.children
import com.google.android.material.navigation.NavigationBarView
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable

/**
 * The native half of "tab-badge": a badge on one of the app's tabs. The web
 * half is bridgekit--tab-badge (rendered by Bridgekit::TabBadge); contract
 * in docs/components/tab-badge.md.
 *
 * Web → native:
 *   "set"  { tab, value }  tab from 0; value "" clears the badge
 * No reply.
 *
 * The activity's bottom navigation (any Material NavigationBarView: Hotwire
 * Native's HotwireBottomNavigationController uses a BottomNavigationView):
 * the Material badge of its tab-th menu item. A number shows as a number,
 * any other text as a dot. The badge is the app's: it stays when the page
 * goes.
 */
class TabBadgeComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "set" -> TabBadgeRequest.decode(message.jsonData)?.let(::set)
            else -> Log.w(TAG, "Unknown tab-badge event: ${message.event}")
        }
    }

    private fun set(request: TabBadgeRequest) {
        val root = bridgeDelegate.destination.fragment.activity?.window?.decorView as? ViewGroup ?: return
        val bar = find(root)
        if (bar == null) {
            Log.w(TAG, "tab-badge: the activity has no bottom navigation")
            return
        }
        if (request.tab !in 0 until bar.menu.size()) {
            Log.w(TAG, "tab-badge: no tab ${request.tab}")
            return
        }
        val id = bar.menu.getItem(request.tab).itemId
        when (val badge = request.badge) {
            is TabBadgeRequest.Badge.None -> bar.removeBadge(id)
            is TabBadgeRequest.Badge.Count -> bar.getOrCreateBadge(id).apply {
                isVisible = true
                number = badge.count
            }
            is TabBadgeRequest.Badge.Dot -> bar.getOrCreateBadge(id).apply {
                isVisible = true
                clearNumber()
            }
        }
    }

    private fun find(group: ViewGroup): NavigationBarView? {
        for (child in group.children) {
            if (child is NavigationBarView) return child
            if (child is ViewGroup) find(child)?.let { return it }
        }
        return null
    }
}

@Serializable
internal data class TabBadgeRequest(val tab: Int, val value: String? = null) {
    sealed interface Badge {
        data object None : Badge
        data class Count(val count: Int) : Badge
        data object Dot : Badge
    }

    /** Blank and "0" clear; a whole number shows as itself; other text is a dot. */
    val badge: Badge
        get() {
            val text = value?.trim().orEmpty()
            val count = text.toIntOrNull()
            return when {
                text.isEmpty() || count == 0 -> Badge.None
                count != null && count > 0 -> Badge.Count(count)
                else -> Badge.Dot
            }
        }

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "tab-badge")
    }
}
