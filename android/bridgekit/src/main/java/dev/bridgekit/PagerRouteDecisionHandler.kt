package dev.bridgekit

import androidx.lifecycle.Lifecycle
import androidx.navigation.NavController
import dev.hotwire.core.turbo.visit.VisitProposal
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.destinations.HotwireDestination
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.routing.Router
import java.lang.ref.WeakReference

/**
 * Keeps to one pager screen: a visit to one of the pager's pages, from a
 * form just saved, a notification or a link, goes back to the screen that is
 * open and turns it to that page, instead of opening a second one on top.
 * Which pages those are is the path configuration's to say, with
 * "pager": true. See docs/components/pager.md.
 *
 *     Hotwire.registerRouteDecisionHandlers(
 *         PagerRouteDecisionHandler(),
 *         AppNavigationRouteDecisionHandler(),
 *         BrowserTabRouteDecisionHandler(),
 *         SystemNavigationRouteDecisionHandler()
 *     )
 *
 * With no pager open in that tab the visit goes on as usual.
 */
class PagerRouteDecisionHandler : Router.RouteDecisionHandler {
    override val name = "bridgekit-pager"

    override fun matches(proposal: VisitProposal, configuration: NavigatorConfiguration) =
        proposal.properties["pager"].toString() == "true" && host(proposal.location) == host(configuration.startLocation)

    override fun handle(proposal: VisitProposal, configuration: NavigatorConfiguration, activity: HotwireActivity): Router.Decision {
        val controller = activity.delegate.findNavigatorHost(configuration.navigatorHostId)?.navController
            ?: return Router.Decision.NAVIGATE
        val screen = PagerScreens.last(controller) ?: return Router.Decision.NAVIGATE

        val isOnScreen = controller.currentBackStackEntry?.id == screen.entry
        if (screen.pager.get()?.show(proposal.location, isOnScreen) != true) return Router.Decision.NAVIGATE
        if (!isOnScreen) {
            val current = activity.delegate.findNavigatorHost(configuration.navigatorHostId)?.navigator?.currentDestination
            val goBack = {
                while (controller.currentBackStackEntry?.id != screen.entry && controller.popBackStack()) Unit
            }
            // As the navigator does before it leaves a screen: it lets go of
            // the web view first.
            current?.run {
                onBeforeNavigation()
                prepareNavigation(goBack)
            } ?: goBack()
        }
        return Router.Decision.CANCEL
    }

    private fun host(url: String) = runCatching { java.net.URI(url).host }.getOrNull()
}

/** The screens with a pager, by where they are in the back stack. */
internal object PagerScreens {
    class Screen(val controller: WeakReference<NavController>, val entry: String, val pager: WeakReference<PagerComponent>, val lifecycle: WeakReference<Lifecycle>)

    private val screens = mutableListOf<Screen>()

    /** Called when a page's pager connects, so the destination is the one on top. */
    fun add(destination: HotwireDestination, pager: PagerComponent) {
        screens.removeAll { it.pager.get() == null || it.lifecycle.get()?.currentState == Lifecycle.State.DESTROYED }
        if (screens.any { it.pager.get() === pager }) return
        val controller = destination.navigator.host.navController
        val entry = controller.currentBackStackEntry?.id ?: return
        if (destination.navigator.currentDestination !== destination) return
        screens += Screen(WeakReference(controller), entry, WeakReference(pager), WeakReference(destination.fragment.lifecycle))
    }

    fun last(controller: NavController) = screens.lastOrNull {
        it.controller.get() === controller && it.pager.get() != null &&
            it.lifecycle.get()?.currentState?.isAtLeast(Lifecycle.State.CREATED) == true
    }
}
