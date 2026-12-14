package dev.bridgekit.demo

import android.content.Intent
import android.os.Bundle
import android.view.View
import androidx.activity.enableEdgeToEdge
import androidx.navigation.fragment.NavHostFragment
import com.google.android.material.bottomnavigation.BottomNavigationView
import dev.bridgekit.Bridgekit
import dev.bridgekit.BridgekitEvent
import dev.bridgekit.BridgekitObservation
import dev.bridgekit.ShortcutsComponent
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.Navigator
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.tabs.HotwireBottomNavigationController
import dev.hotwire.navigation.tabs.HotwireBottomTab
import dev.hotwire.navigation.tabs.navigatorConfigurations
import dev.hotwire.navigation.util.applyDefaultImeWindowInsets

class MainActivity : HotwireActivity() {
    private lateinit var tabs: HotwireBottomNavigationController

    /** A shortcut's or notification's URL that arrived before the navigator was ready. */
    private var pendingUrl: String? = null
    private var navigatorReady = false
    private lateinit var notificationTaps: BridgekitObservation

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        findViewById<View>(R.id.root).applyDefaultImeWindowInsets()

        tabs = HotwireBottomNavigationController(this, findViewById<BottomNavigationView>(R.id.bottom_nav))
        tabs.load(demoTabs)
        tabs.setOnTabSelectedListener { _, _ -> updateTabBar() }

        // push: a tapped notification's "url" (FCM puts the data in the extras).
        notificationTaps = Bridgekit.observe(BridgekitEvent.NotificationUrl, replay = true, ::open)
        Bridgekit.notificationOpened(intent, base = BuildConfig.DEMO_URL)

        // shortcuts: the quick action that launched the app.
        if (savedInstanceState == null) ShortcutsComponent.url(intent)?.let(::open)
    }

    override fun onNavigatorReady(navigator: Navigator) {
        super.onNavigatorReady(navigator)
        navigatorReady = true
        // A pushed page hides the bottom navigation; a tab's own first page keeps it.
        navigator.host.navController.addOnDestinationChangedListener { _, _, _ -> updateTabBar() }
        // The start page's fragment is only attached now; route once it has its view.
        pendingUrl?.let { url ->
            pendingUrl = null
            window.decorView.post { tabs.route(url) }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        Bridgekit.notificationOpened(intent, base = BuildConfig.DEMO_URL)
        ShortcutsComponent.url(intent)?.let(::open)
    }

    override fun onDestroy() {
        notificationTaps.cancel()
        super.onDestroy()
    }

    /** The bottom navigation shows on a tab's first page only, as on iOS. */
    private fun updateTabBar() {
        val host = supportFragmentManager.findFragmentById(tabs.currentTab.configuration.navigatorHostId) as? NavHostFragment
        val pushed = host?.navController?.previousBackStackEntry != null
        val visibility = if (pushed) HotwireBottomNavigationController.Visibility.HIDDEN
            else HotwireBottomNavigationController.Visibility.DEFAULT
        if (tabs.visibility != visibility) tabs.visibility = visibility
    }

    private fun open(url: String) {
        if (navigatorReady) tabs.route(url) else pendingUrl = url
    }

    override fun navigatorConfigurations() = demoTabs.navigatorConfigurations
}

/** Two tabs: tab-action and tab-badge need a bar, and tab-badge's page badges the second. */
private val demoTabs = listOf(
    HotwireBottomTab(
        title = "Components",
        iconResId = R.drawable.tab_components,
        configuration = NavigatorConfiguration(
            name = "components",
            navigatorHostId = R.id.components_navigator_host,
            startLocation = BuildConfig.DEMO_URL
        )
    ),
    HotwireBottomTab(
        title = "Inbox",
        iconResId = R.drawable.tab_inbox,
        configuration = NavigatorConfiguration(
            name = "inbox",
            navigatorHostId = R.id.inbox_navigator_host,
            startLocation = "${BuildConfig.DEMO_URL}/components/tab-badge"
        )
    )
)
