import Bridgekit
import BridgekitStripe
import HotwireNative
import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    // tabs: which tabs there are, or none, is the server's (demo/rails/app/views/layouts/_tabs.html.erb).
    private lazy var tabBarController = BridgekitTabBarController(url: Demo.url, navigatorDelegate: self)
    private var notificationTaps: BridgekitObservation?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        window?.rootViewController = tabBarController
        window?.makeKeyAndVisible()
        tabBarController.start()

        // push: a tapped notification's page; replay, as a cold launch's tap comes first.
        notificationTaps = Bridgekit.observe(.notificationURL, replay: true) { [weak self] url in
            self?.tabBarController.activeNavigator.route(url)
        }

        // shortcuts: a quick action that launched the app.
        if let item = connectionOptions.shortcutItem, let url = ShortcutsComponent.url(for: item) {
            tabBarController.activeNavigator.route(url)
        }
    }

    // stripe-payment: a bank's page (3D Secure, iDEAL…) sending the person back.
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            BridgekitStripe.handle(context.url)
        }
    }

    // shortcuts: a quick action while the app was running.
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
        guard let url = ShortcutsComponent.url(for: shortcutItem) else { return false }
        tabBarController.activeNavigator.route(url)
        return true
    }
}

extension SceneDelegate: NavigatorDelegate {
    func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
        .accept
    }
}
