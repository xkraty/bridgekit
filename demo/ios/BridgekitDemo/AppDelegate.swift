import Bridgekit
import BridgekitStripe
import HotwireNative
import UIKit
import UserNotifications

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Hotwire.loadPathConfiguration(from: [
            .file(Bundle.main.url(forResource: "path-configuration", withExtension: "json")!),
            .server(Demo.url.appendingPathComponent("configurations/ios_v1.json"))
        ])
        Hotwire.config.applicationUserAgentPrefix = "bridgekit demo;"
        Hotwire.config.backButtonDisplayMode = .minimal

        // A pushed page hides the tab bar; a tab's own first page keeps it.
        Hotwire.config.hideTabBarWhenPushed = true
        #if DEBUG
        Hotwire.config.debugLoggingEnabled = true
        #endif

        // Every bridgekit component, as an app registers them, Stripe's too.
        Hotwire.registerBridgeComponents(Bridgekit.components + BridgekitStripe.components)

        // pager: a visit to a day goes to the pager that is open.
        Hotwire.registerRouteDecisionHandlers([
            PagerRouteDecisionHandler(),
            AppNavigationRouteDecisionHandler(),
            SafariViewControllerRouteDecisionHandler(),
            SystemNavigationRouteDecisionHandler()
        ])

        // stripe-payment: where bank pages send the person back (URL Types in Info.plist).
        BridgekitStripe.returnURL = "bridgekit-demo://stripe-redirect"

        // sign-in: Google needs an iOS OAuth client id (Config/Local.xcconfig).
        SignInComponent.googleClientID = Demo.googleClientID

        // lock: watch the scenes from launch, so a cold start locks before the first page.
        AppLock.shared.install()

        // push: show a notification that arrives while the app is open.
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    // push: APNs' answer to the registration the push component starts.
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Bridgekit.post(.deviceToken, deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Bridgekit.post(.deviceTokenFailed, error)
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound, .badge]
    }

    // push: a tapped notification's "url" goes to the scene, which routes it.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        Bridgekit.notificationOpened(response, base: Demo.url)
    }
}
