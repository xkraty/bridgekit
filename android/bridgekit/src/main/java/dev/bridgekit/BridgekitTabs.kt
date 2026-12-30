package dev.bridgekit

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.os.Bundle
import androidx.core.view.isVisible
import androidx.fragment.app.Fragment
import androidx.fragment.app.FragmentManager
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.navigation.NavController
import com.google.android.material.bottomnavigation.BottomNavigationView
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.turbo.config.context
import dev.hotwire.core.turbo.nav.PresentationContext
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.destinations.HotwireDestination
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.navigator.NavigatorHost
import dev.hotwire.navigation.tabs.HotwireBottomNavigationController
import dev.hotwire.navigation.tabs.HotwireBottomTab
import dev.hotwire.navigation.util.displayBackButton
import dev.hotwire.navigation.util.displayBackButtonAsCloseIcon
import kotlinx.serialization.SerializationException

/**
 * Bottom navigation whose tabs come from Rails: up to five, a different menu
 * per state (signed in, admin), or none, for a landing or sign-in page. The
 * native half of "tabs"; contract in docs/components/tabs.md.
 *
 * ```
 * class MainActivity : HotwireActivity() {
 *     private val tabs by lazy { BridgekitTabs(this, ROOT_URL) }
 *
 *     override fun navigatorConfigurations() = tabs.navigatorConfigurations
 *
 *     override fun onCreate(savedInstanceState: Bundle?) {
 *         super.onCreate(savedInstanceState)
 *         setContentView(R.layout.bridgekit_tabs)
 *         tabs.start()
 *     }
 * }
 * ```
 *
 * bridgekit_tabs has five navigator hosts, the slots, and the bar, run by
 * Hotwire Native's HotwireBottomNavigationController. A slot loads its page
 * the first time it is selected, so the ones a menu doesn't use cost
 * nothing. Another menu puts new hosts in the slots, so every tab starts at
 * its first page. No tabs is the first slot with the bar hidden. The last
 * menu is kept on the phone, so the next launch shows its tabs at once; the
 * first launch has none.
 *
 * [startUrl] is where the app opens while it has no tabs. With
 * [hideWhenPushed] the bar shows on each tab's first page only.
 */
class BridgekitTabs(
    private val activity: HotwireActivity,
    private val startUrl: String,
    private val hideWhenPushed: Boolean = false
) {
    private val store by lazy { activity.getSharedPreferences("bridgekit.tabs", Context.MODE_PRIVATE) }
    private var menu = saved() ?: TabsMenu()

    /** The page the no-tabs state starts at, when one asked for it (after signing out). */
    private var page: String? = null

    /**
     * The first page of the no-tabs state that said so: the landing or
     * sign-in page, which [startUrl] may have redirected to.
     */
    private var landing: String? = null

    /** A menu that came while the activity couldn't change its fragments. */
    private var pending: (() -> Unit)? = null

    /** The slots that had pages open when the activity went, until they have them again. */
    private var opened = emptyList<Int>()

    private lateinit var bar: BottomNavigationView
    private lateinit var controller: HotwireBottomNavigationController

    private val destinationListener = NavController.OnDestinationChangedListener { _, _, _ -> updateVisibility() }

    /** For the activity's navigatorConfigurations(): one per slot. */
    val navigatorConfigurations: List<NavigatorConfiguration>
        get() = SLOTS.mapIndexed { index, slot ->
            NavigatorConfiguration(
                name = "bridgekit-tab-${index + 1}",
                startLocation = menu.tabs.getOrNull(index)?.url ?: page ?: startUrl,
                navigatorHostId = slot
            )
        }

    /** Shows the last menu, or [startUrl] without a bar. Call it in onCreate, after setContentView. */
    fun start() {
        bar = checkNotNull(activity.findViewById(R.id.bridgekit_tab_bar)) {
            "BridgekitTabs needs R.layout.bridgekit_tabs in the activity's content view"
        }
        bar.setTag(R.id.bridgekit_tabs, this)
        bar.isVisible = !menu.isEmpty
        controller = HotwireBottomNavigationController(
            activity = activity,
            view = bar,
            initialVisibility = visibility(pushed = false),
            lazyLoadTabs = true
        )
        controller.setOnTabSelectedListener { _, _ -> updateVisibility() }
        // The activity is made again on a change of dark mode, among others:
        // the slots and the bar get their state back, so the tab must match.
        val state = activity.savedStateRegistry
        val restored = state.consumeRestoredStateForKey(STATE)
        page = restored?.getString("page")
        landing = restored?.getString("landing")
        opened = restored?.getIntegerArrayList("opened").orEmpty()
        state.registerSavedStateProvider(STATE) {
            Bundle().apply {
                putInt("tab", bar.selectedItemId)
                putString("page", page)
                putString("landing", landing)
                putIntegerArrayList("opened", ArrayList(opened.union(SLOTS.indices.filter { isOpen(it) })))
            }
        }
        load((restored?.getInt("tab") ?: 0).coerceIn(0, (menu.tabs.size - 1).coerceAtLeast(0)))

        activity.lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onResume(owner: LifecycleOwner) {
                reopen()
                pending?.let { change ->
                    pending = null
                    bar.post(change)
                }
            }
        })
    }

    /** Opens [url] in the selected tab, once it can: a notification's or a shortcut's page. */
    fun route(url: String) {
        whenShowing { activity.delegate.currentNavigator?.route(url) }
    }

    /**
     * A page said which menu the app has. Nothing happens while it stays the
     * same. Only the selected tab's pages count.
     */
    internal fun set(next: TabsMenu, page: String, from: HotwireDestination) {
        if (from.navigator !== activity.delegate.currentNavigator) return
        // After this message: a new menu takes the screen it came from away.
        bar.post { change(next, page) }
    }

    private fun change(next: TabsMenu, from: String) {
        if (activity.isDestroyed) return
        when (menu.changeTo(next)) {
            TabsMenu.Change.NONE -> if (next.isEmpty && landing == null) landing = from
            TabsMenu.Change.RELABEL -> {
                menu = next
                save()
                next.tabs.forEachIndexed { index, tab ->
                    bar.menu.getItem(index).setTitle(tab.title).setIcon(TabIcons.resource(activity, tab.androidIcon))
                }
            }
            TabsMenu.Change.SWAP -> {
                if (activity.supportFragmentManager.isStateSaved) pending = { change(next, from) } else swap(next, from)
            }
        }
    }

    private fun swap(next: TabsMenu, from: String) {
        // The no-tabs state's own first page doesn't follow into the tabs:
        // after signing in it may be refreshed before the next page opens.
        val left = if (menu.isEmpty) listOfNotNull(startUrl, page, landing) else emptyList()
        menu = next
        page = from.takeIf { next.isEmpty }
        landing = page
        save()

        val start = if (next.isEmpty) TabsMenu.Start(0, exact = true) else next.startFor(from)
        SLOTS.indices.forEach(bar::removeBadge)

        // Out first, in a transaction of their own: a host only registers
        // with the activity's delegate once the old one with its id is gone.
        val fragments = activity.supportFragmentManager
        fragments.beginTransaction().apply {
            SLOTS.mapNotNull(fragments::findFragmentById).forEach { remove(it) }
        }.commitNow()
        // The one host that loads as it goes in.
        activity.delegate.setCurrentNavigator(navigatorConfigurations[start.index])
        fragments.beginTransaction().apply {
            SLOTS.forEach { add(it, NavigatorHost()) }
        }.commitNow()

        load(start.index)
        // A page that isn't a tab's own first page (where someone was going
        // when asked to sign in) opens on top of its tab.
        if (!start.exact && left.none { TabsMenu.same(it, from) }) route(from)
    }

    private fun load(index: Int) {
        // The last load's listeners would take this one's selection for a tap.
        bar.setOnItemSelectedListener(null)
        bar.setOnItemReselectedListener(null)
        controller.load(
            tabs = navigatorConfigurations.mapIndexed { slot, configuration ->
                val tab = menu.tabs.getOrNull(slot)
                HotwireBottomTab(
                    title = tab?.title.orEmpty(),
                    iconResId = TabIcons.resource(activity, tab?.androidIcon),
                    isVisible = tab != null,
                    configuration = configuration
                )
            },
            selectedTabIndex = index
        )
        SLOTS.forEach { host(it)?.navController?.addOnDestinationChangedListener(destinationListener) }
        updateVisibility()
    }

    /**
     * Gives the tabs that aren't selected their pages back. Hotwire Native
     * leaves that to their next selection, and one the activity is made
     * again before loses them: it stays blank.
     */
    private fun reopen() {
        val slots = opened.filterNot(::isOpen)
        opened = emptyList()
        if (slots.isEmpty()) return

        val configurations = navigatorConfigurations
        slots.forEach {
            activity.delegate.setCurrentNavigator(configurations[it])
            host(SLOTS[it])?.let(::showBack)
        }
        activity.delegate.setCurrentNavigator(controller.currentTab.configuration)
    }

    /** The page came back before its tab knew what is under it, so it has no way back in its toolbar. */
    private fun showBack(host: NavigatorHost) {
        if (host.navController.previousBackStackEntry == null) return
        val page = host.childFragmentManager.primaryNavigationFragment as? HotwireDestination ?: return
        page.toolbarForNavigation()?.let { if (page.isModal) it.displayBackButtonAsCloseIcon() else it.displayBackButton() }
    }

    private fun isOpen(slot: Int) = host(SLOTS[slot])?.navController?.currentBackStackEntry != null

    private fun updateVisibility() {
        val navigation = currentHost()?.navController
        val pushed = navigation?.previousBackStackEntry != null
        // Hotwire Native hides the bar on a modal page itself, but not on one
        // that comes back when the activity is made again.
        val location = navigation?.currentBackStackEntry?.arguments?.getString("location")
        val modal = location != null && Hotwire.config.pathConfiguration.properties(location).context == PresentationContext.MODAL
        val visibility = if (modal) HotwireBottomNavigationController.Visibility.HIDDEN else visibility(pushed)
        if (controller.visibility != visibility) controller.visibility = visibility
    }

    private fun visibility(pushed: Boolean) =
        if (menu.isEmpty || (hideWhenPushed && pushed)) HotwireBottomNavigationController.Visibility.HIDDEN
        else HotwireBottomNavigationController.Visibility.DEFAULT

    /** Runs [block] once the selected tab has a screen up, which a new host doesn't at first. */
    private fun whenShowing(block: () -> Unit) {
        val screens = currentHost()?.childFragmentManager ?: return
        if (screens.fragments.any { it.isResumed }) return block()

        screens.registerFragmentLifecycleCallbacks(object : FragmentManager.FragmentLifecycleCallbacks() {
            override fun onFragmentResumed(manager: FragmentManager, fragment: Fragment) {
                manager.unregisterFragmentLifecycleCallbacks(this)
                bar.post(block)
            }
        }, false)
    }

    private fun currentHost() = host(controller.currentTab.configuration.navigatorHostId)

    private fun host(slot: Int) = activity.supportFragmentManager.findFragmentById(slot) as? NavigatorHost

    // Kept with startUrl: a build for another server starts without a menu.
    private fun saved(): TabsMenu? {
        if (store.getString("url", null) != startUrl) return null
        return try {
            store.getString("menu", null)?.let { Messages.json.decodeFromString(TabsMenu.serializer(), it) }
        } catch (error: SerializationException) {
            null
        }
    }

    private fun save() {
        store.edit()
            .putString("url", startUrl)
            .putString("menu", Messages.json.encodeToString(TabsMenu.serializer(), menu))
            .apply()
    }

    internal companion object {
        private const val STATE = "bridgekit.tabs"

        val SLOTS = listOf(
            R.id.bridgekit_tab_1, R.id.bridgekit_tab_2, R.id.bridgekit_tab_3, R.id.bridgekit_tab_4, R.id.bridgekit_tab_5
        )

        fun of(activity: Activity): BridgekitTabs? =
            activity.findViewById<BottomNavigationView>(R.id.bridgekit_tab_bar)?.getTag(R.id.bridgekit_tabs) as? BridgekitTabs
    }
}

/**
 * A tab's icon: a drawable the app ships, else one of the set bridgekit has
 * for tabs (docs/components/tabs.md#icons), else the platform's; 0 for none.
 */
internal object TabIcons {
    @SuppressLint("DiscouragedApi")
    fun resource(context: Context, name: String?): Int {
        val resource = Bridgekit.resourceName(name) ?: return 0
        return names(resource).firstNotNullOfOrNull { (icon, inPackage) ->
            context.resources.getIdentifier(icon, "drawable", inPackage ?: context.packageName).takeIf { it != 0 }
        } ?: 0
    }

    /** Where to look, in order: name and package, null for the app's. */
    internal fun names(resource: String): List<Pair<String, String?>> = listOf(
        resource to null,
        // The set is drawn filled, so SF Symbols' "house" and "house.fill" are one.
        "bridgekit_tab_${resource.removeSuffix("_fill")}" to null,
        resource to "android"
    )
}
