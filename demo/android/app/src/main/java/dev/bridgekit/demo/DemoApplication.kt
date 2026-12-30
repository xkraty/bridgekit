package dev.bridgekit.demo

import android.app.Application
import dev.bridgekit.AppLock
import dev.bridgekit.Bridgekit
import dev.bridgekit.PagerRouteDecisionHandler
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.navigation.config.registerBridgeComponents
import dev.hotwire.navigation.config.registerRouteDecisionHandlers
import dev.hotwire.navigation.routing.AppNavigationRouteDecisionHandler
import dev.hotwire.navigation.routing.BrowserTabRouteDecisionHandler
import dev.hotwire.navigation.routing.SystemNavigationRouteDecisionHandler
import dev.bridgekit.stripe.BridgekitStripe

class DemoApplication : Application() {
    override fun onCreate() {
        super.onCreate()

        Hotwire.config.applicationUserAgentPrefix = "bridgekit demo;"
        Hotwire.config.webViewDebuggingEnabled = BuildConfig.DEBUG
        Hotwire.loadPathConfiguration(
            context = this,
            location = PathConfiguration.Location(
                assetFilePath = "json/path-configuration.json",
                remoteFileUrl = "${BuildConfig.DEMO_URL}/configurations/android_v1.json"
            )
        )

        // Every bridgekit component, as an app registers them.
        Hotwire.registerBridgeComponents(*(Bridgekit.components + BridgekitStripe.components).toTypedArray())

        // pager: a visit to a day goes to the pager that is open.
        Hotwire.registerRouteDecisionHandlers(
            PagerRouteDecisionHandler(),
            AppNavigationRouteDecisionHandler(),
            BrowserTabRouteDecisionHandler(),
            SystemNavigationRouteDecisionHandler()
        )

        // lock: watch the app from launch, so a cold start locks before the first page.
        AppLock.install(this)
    }
}
