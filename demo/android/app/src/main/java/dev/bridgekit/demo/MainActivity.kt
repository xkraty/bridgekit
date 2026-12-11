package dev.bridgekit.demo

import android.content.Intent
import android.os.Bundle
import android.view.View
import androidx.activity.enableEdgeToEdge
import com.google.android.material.bottomnavigation.BottomNavigationView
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

    /** A shortcut's URL that arrived before the navigator was ready. */
    private var pendingShortcut: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        findViewById<View>(R.id.root).applyDefaultImeWindowInsets()

        tabs = HotwireBottomNavigationController(this, findViewById<BottomNavigationView>(R.id.bottom_nav))
        tabs.load(demoTabs)

        // shortcuts: the quick action that launched the app.
        if (savedInstanceState == null) pendingShortcut = ShortcutsComponent.url(intent)
    }

    override fun onNavigatorReady(navigator: Navigator) {
        super.onNavigatorReady(navigator)
        pendingShortcut?.let { url ->
            pendingShortcut = null
            navigator.route(url)
        }
    }

    // shortcuts: a quick action while the app was running.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        ShortcutsComponent.url(intent)?.let { tabs.route(it) }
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
