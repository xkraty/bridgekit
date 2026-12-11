import Foundation
import Testing
import UIKit
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct ShareThemeTests {
    @Test func shareJoinsTheRightOfTheBarAndLeavesOnDisconnect() throws {
        let screen = FakeScreen()
        let other = UIBarButtonItem(title: "Save")
        screen.navigationItem.rightBarButtonItems = [other]
        // The component holds its delegate weakly: keep the bridge alive.
        let bridge = FakeBridge(destination: screen)
        let component = ShareComponent(destination: screen, delegate: bridge)
        defer { withExtendedLifetime(bridge) {} }

        component.didReceive(message: message("share", "connect", ##"{"url":"https://example.test/b/1","color":"#f00"}"##))
        let items = try #require(screen.navigationItem.rightBarButtonItems)
        #expect(items.count == 2)
        #expect(items.first === other)
        #expect(items.last?.accessibilityLabel == "Share")

        component.didReceive(message: message("share", "connect", ##"{"url":"https://example.test/b/1","color":"#f00"}"##))
        #expect(screen.navigationItem.rightBarButtonItems?.count == 2)

        component.didReceive(message: message("share", "disconnect"))
        #expect(screen.navigationItem.rightBarButtonItems?.count == 1)
        #expect(screen.navigationItem.rightBarButtonItems?.first === other)
    }

    @Test func theShareButtonTakesThePagesColour() {
        let item = Share.item(for: .init(url: "https://example.test", color: "#00ff00")) {}
        var green: CGFloat = 0
        item.tintColor?.getRed(nil, green: &green, blue: nil, alpha: nil)
        #expect(green == 1)
    }

    @Test func themesAreLightDarkOrTheSystems() {
        #expect(Theme.style(for: "light") == .light)
        #expect(Theme.style(for: "dark") == .dark)
        #expect(Theme.style(for: "") == .unspecified)
        #expect(Theme.style(for: nil) == .unspecified)
    }

    @Test func aThemeChangeIsPostedOnce() {
        let window = UIWindow()
        let original = Theme.windows
        Theme.windows = { [window] }
        defer { Theme.windows = original }
        var heard: [UIUserInterfaceStyle] = []
        let watching = Bridgekit.observe(.themeChanged) { heard.append($0) }
        defer { watching.cancel() }

        Theme.apply(.dark)
        Theme.apply(.dark)
        Theme.apply(.unspecified)

        #expect(window.overrideUserInterfaceStyle == .unspecified)
        #expect(heard == [.dark, .unspecified])
    }
}
