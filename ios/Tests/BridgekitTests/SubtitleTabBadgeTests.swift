import Foundation
import Testing
import UIKit
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct SubtitleTabBadgeTests {
    @available(iOS 26.0, *)
    @Test func theSubtitleGoesUnderTheTitleAndLeavesOnDisconnect() {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = SubtitleComponent(destination: screen, delegate: bridge)
        defer { withExtendedLifetime(bridge) {} }

        component.didReceive(message: message("subtitle", "connect", #"{"subtitle":"Thu 11 Dec"}"#))
        #expect(screen.navigationItem.subtitle == "Thu 11 Dec")
        #expect(screen.navigationItem.largeSubtitle == "Thu 11 Dec")

        component.didReceive(message: message("subtitle", "disconnect"))
        #expect(screen.navigationItem.subtitle == nil)
    }

    @available(iOS 26.0, *)
    @Test func disconnectLeavesASubtitleItDidntSet() {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = SubtitleComponent(destination: screen, delegate: bridge)
        defer { withExtendedLifetime(bridge) {} }

        component.didReceive(message: message("subtitle", "connect", #"{"subtitle":"Thu 11 Dec"}"#))
        screen.navigationItem.subtitle = "The app's own"
        component.didReceive(message: message("subtitle", "disconnect"))
        #expect(screen.navigationItem.subtitle == "The app's own")
    }

    @Test func blankAndZeroClearTheBadge() throws {
        func badge(_ json: String) throws -> String? {
            try JSONDecoder().decode(TabBadge.Request.self, from: Data(json.utf8)).badge
        }
        #expect(try badge(#"{"tab":1,"value":"3"}"#) == "3")
        #expect(try badge(#"{"tab":1,"value":" "}"#) == nil)
        #expect(try badge(#"{"tab":1,"value":"0"}"#) == nil)
        #expect(try badge(#"{"tab":1}"#) == nil)
    }

    @Test func setsTheBadgeOfTheTabAtTheIndex() {
        let tabs = UITabBarController()
        let first = UIViewController(), second = UIViewController()
        first.tabBarItem = UITabBarItem(title: "Agenda", image: nil, tag: 0)
        second.tabBarItem = UITabBarItem(title: "Requests", image: nil, tag: 1)
        tabs.viewControllers = [first, second]

        TabBadge.set("3", at: 1, in: tabs)
        #expect(second.tabBarItem.badgeValue == "3")
        #expect(first.tabBarItem.badgeValue == nil)

        TabBadge.set(nil, at: 1, in: tabs)
        #expect(second.tabBarItem.badgeValue == nil)

        TabBadge.set("9", at: 5, in: tabs) // no such tab: nothing
    }
}
