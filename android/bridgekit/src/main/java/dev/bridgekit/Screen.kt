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

/** The tag bridgekit's FAB carries, so a toast can sit above it. */
internal const val FAB_TAG = "bridgekit-fab"
