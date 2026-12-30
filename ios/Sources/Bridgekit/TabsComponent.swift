// The native half of "tabs": the app's tab bar, or none, as Rails says. The
// web half is bridgekit--tabs (rendered by Bridgekit::Tabs); contract in
// docs/components/tabs.md.
//
// Web → native:
//   "set"  { name, url, tabs: [{ title, url, iosIcon? }] }  no tabs: no tab
//          bar. `url` is the page's own.
// No reply.
//
// The work is BridgekitTabBarController's, which the app makes its window's
// root. In an app with another root this does nothing.

import HotwireNative
import UIKit

public final class TabsComponent: BridgeComponent {
    override public nonisolated class var name: String { "tabs" }

    override public func onReceive(message: Message) {
        guard message.event == "set" else {
            return logger.warning("Unknown tabs event: \(message.event)")
        }
        guard let request: TabsRequest = message.data(), let viewController = delegate?.destination as? UIViewController else { return }
        guard let menu = request.menu else {
            return logger.warning("tabs: up to \(TabsMenu.limit) tabs, all on the page's own site")
        }
        // After this message: a new menu takes the screen it came from away.
        DispatchQueue.main.async { [weak viewController] in
            guard let viewController, let tabs = BridgekitTabBarController.containing(viewController) else {
                return logger.warning("tabs: the page isn't in a BridgekitTabBarController")
            }
            if tabs.isActive(viewController) { tabs.set(menu, from: request.url) }
        }
    }
}
