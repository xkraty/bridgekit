package dev.bridgekit

import android.view.ViewGroup
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The screen's HotwireView: the FrameLayout under the toolbar that holds the
 * web view, where the FAB and the menu's anchor go. Null before the
 * fragment has a view.
 */
internal fun HotwireDestination.hotwireView(): ViewGroup? =
    fragment.view?.findViewById(dev.hotwire.navigation.R.id.hotwire_view)

internal object Screen {
    /**
     * The index in [host] right above the web view's container, for a view
     * that belongs to the page (the FAB): under the progress, screenshot and
     * error views Hotwire puts over it.
     */
    fun aboveWebView(host: ViewGroup): Int {
        val container = host.findViewById<android.view.View>(dev.hotwire.navigation.R.id.hotwire_webView_container)
        val index = container?.let(host::indexOfChild) ?: -1
        return if (index >= 0) index + 1 else host.childCount
    }
}

/** The tag bridgekit's FAB carries, so a toast can sit above it. */
internal const val FAB_TAG = "bridgekit-fab"
