// The native half of "tab-badge": a badge on one of the app's tabs. The web
// half is bridgekit--tab-badge (rendered by Bridgekit::TabBadge); contract
// in docs/components/tab-badge.md.
//
// Web → native:
//   "set"  { tab, value }  tab from 0; value "" clears the badge
// No reply.
//
// The tab bar controller holding the page's screen: its UITab's badgeValue
// on iOS 18+ when the app builds its tabs as UITabs (Hotwire Native's
// HotwireTabBarController does), else the tab bar item's. A tab-action's
// tab comes after the app's, so the indexes don't move. The badge is the
// app's: it stays when the page goes.

import HotwireNative
import UIKit

public final class TabBadgeComponent: BridgeComponent {
    override public nonisolated class var name: String { "tab-badge" }

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "set":
            guard let request: TabBadge.Request = message.data(),
                  let tabBarController = viewController?.tabBarController else { return }
            TabBadge.set(request.badge, at: request.tab, in: tabBarController)
        default:
            logger.warning("Unknown tab-badge event: \(message.event)")
        }
    }
}

@MainActor
enum TabBadge {
    struct Request: Decodable, Equatable {
        let tab: Int
        var value: String?

        /// The badge to show, nil to clear: blank and "0" clear.
        var badge: String? {
            guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty, value != "0" else { return nil }
            return value
        }
    }

    static func set(_ badge: String?, at index: Int, in tabBarController: UITabBarController) {
        guard index >= 0 else { return }
        if #available(iOS 18.0, *), !tabBarController.tabs.isEmpty {
            guard index < tabBarController.tabs.count else {
                return logger.warning("tab-badge: no tab \(index); the app has \(tabBarController.tabs.count)")
            }
            tabBarController.tabs[index].badgeValue = badge
            return
        }
        guard let items = tabBarController.tabBar.items, index < items.count else {
            return logger.warning("tab-badge: no tab \(index)")
        }
        items[index].badgeValue = badge
    }
}
