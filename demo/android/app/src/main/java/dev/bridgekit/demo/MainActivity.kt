package dev.bridgekit.demo

import android.content.Intent
import android.os.Bundle
import android.view.View
import androidx.activity.enableEdgeToEdge
import dev.bridgekit.Bridgekit
import dev.bridgekit.BridgekitEvent
import dev.bridgekit.BridgekitObservation
import dev.bridgekit.BridgekitTabs
import dev.bridgekit.ShortcutsComponent
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.util.applyDefaultImeWindowInsets

class MainActivity : HotwireActivity() {
    // tabs: which tabs there are, or none, is the server's (demo/rails/app/views/layouts/_tabs.html.erb).
    private val tabs by lazy { BridgekitTabs(this, BuildConfig.DEMO_URL, hideWhenPushed = true) }
    private lateinit var notificationTaps: BridgekitObservation

    override fun navigatorConfigurations() = tabs.navigatorConfigurations

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(dev.bridgekit.R.layout.bridgekit_tabs)
        findViewById<View>(dev.bridgekit.R.id.bridgekit_tabs_root).applyDefaultImeWindowInsets()
        tabs.start()

        // push: a tapped notification's "url" (FCM puts the data in the extras).
        notificationTaps = Bridgekit.observe(BridgekitEvent.NotificationUrl, replay = true, tabs::route)
        Bridgekit.notificationOpened(intent, base = BuildConfig.DEMO_URL)

        // shortcuts: the quick action that launched the app.
        if (savedInstanceState == null) ShortcutsComponent.url(intent)?.let(tabs::route)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        Bridgekit.notificationOpened(intent, base = BuildConfig.DEMO_URL)
        ShortcutsComponent.url(intent)?.let(tabs::route)
    }

    override fun onDestroy() {
        notificationTaps.cancel()
        super.onDestroy()
    }
}
