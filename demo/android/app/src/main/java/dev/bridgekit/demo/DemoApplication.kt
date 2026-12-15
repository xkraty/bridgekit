package dev.bridgekit.demo

import android.app.Application
import dev.bridgekit.AppLock
import dev.bridgekit.Bridgekit
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.navigation.config.registerBridgeComponents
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

        // lock: watch the app from launch, so a cold start locks before the first page.
        AppLock.install(this)
    }
}
