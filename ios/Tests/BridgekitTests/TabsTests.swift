import Foundation
@preconcurrency import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

private func url(_ path: String) -> URL { URL(string: "https://example.test\(path)")! }

private func menu(_ name: String, _ paths: String...) -> TabsMenu {
    TabsMenu(name: name, tabs: paths.map { TabsMenu.Tab(title: "Tab \($0)", url: url($0), iosIcon: "star") })
}

struct TabsMenuTests {
    @Test func onlyAnotherNameOrAddressStartsTheTabsAfresh() {
        let main = menu("main", "/agenda", "/settings")
        #expect(main.change(to: main) == .none)
        #expect(main.change(to: menu("admin", "/agenda", "/settings")) == .swap)
        #expect(main.change(to: menu("main", "/agenda")) == .swap)
        #expect(main.change(to: .none) == .swap)
        #expect(TabsMenu.none.change(to: main) == .swap)
        #expect(TabsMenu.none.change(to: menu("landing")) == .none)

        let renamed = TabsMenu(name: "main", tabs: main.tabs.map { .init(title: "Otra", url: $0.url) })
        #expect(main.change(to: renamed) == .relabel)
    }

    @Test func aPageStartsInItsOwnTab() {
        let main = menu("main", "/", "/agenda", "/agenda/team")
        #expect(main.start(for: url("/")) == (0, true))
        #expect(main.start(for: url("/agenda/?day=2")) == (1, true))
        #expect(main.start(for: url("/agenda/2026-12-29")) == (1, false))
        #expect(main.start(for: url("/agenda/team/1")) == (2, false))
        #expect(main.start(for: url("/agendas")) == (0, false))
        #expect(menu("main", "/agenda", "/settings").start(for: url("/people/1")) == (0, false))
    }

    @Test func tabsStayOnThePagesSite() throws {
        func menu(_ json: String) throws -> TabsMenu? {
            try JSONDecoder().decode(TabsRequest.self, from: Data(json.utf8)).menu
        }
        #expect(try menu(#"{"name":"main","url":"https://example.test/a","tabs":[{"title":"A","url":"https://example.test/a","iosIcon":"star","androidIcon":"star"}]}"#)?.tabs.count == 1)
        #expect(try menu(#"{"name":"main","url":"https://example.test/a","tabs":[{"title":"A","url":"https://other.test/a"}]}"#) == nil)
        #expect(try menu(#"{"name":"none","url":"https://example.test/a","tabs":[]}"#)?.isEmpty == true)
    }
}

@MainActor
@Suite(.serialized)
struct BridgekitTabBarControllerTests {
    private func controller(_ defaults: UserDefaults) -> (BridgekitTabBarController, UIWindow) {
        let tabs = BridgekitTabBarController(url: url("/"), defaults: defaults)
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        return (tabs, window)
    }

    private func defaults() -> UserDefaults {
        let name = "bridgekit.tabs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func locations(_ tabs: BridgekitTabBarController) -> [URL?] {
        tabs.activeNavigator.rootViewController.viewControllers.map { ($0 as? Visitable)?.initialVisitableURL }
    }

    private func titles(_ tabs: BridgekitTabBarController) -> [String] {
        if #available(iOS 18.0, *) { return tabs.tabs.map(\.title) }
        return tabs.viewControllers?.map { $0.tabBarItem.title ?? "" } ?? []
    }

    private func barHidden(_ tabs: BridgekitTabBarController) -> Bool {
        if #available(iOS 18.0, *) { return tabs.isTabBarHidden }
        return tabs.tabBar.isHidden
    }

    @Test func theFirstLaunchHasNoTabBar() {
        let (tabs, window) = controller(defaults())
        defer { window.isHidden = true }
        tabs.start()

        #expect(barHidden(tabs))
        #expect(locations(tabs) == [url("/")])
    }

    @Test func signingInShowsTheMenuAndSigningOutTakesItAway() {
        let (tabs, window) = controller(defaults())
        defer { window.isHidden = true }
        tabs.start()

        tabs.set(menu("main", "/agenda", "/people", "/settings"), from: url("/settings"))
        #expect(!barHidden(tabs))
        #expect(titles(tabs) == ["Tab /agenda", "Tab /people", "Tab /settings"])
        #expect(tabs.selectedIndex == 2)
        #expect(locations(tabs) == [url("/settings")])

        tabs.set(.none, from: url("/session/new"))
        #expect(barHidden(tabs))
        #expect(tabs.selectedIndex == 0)
        #expect(locations(tabs) == [url("/session/new")])
    }

    @Test func theSignInPageStaysOutOfTheTabs() {
        let (tabs, window) = controller(defaults())
        defer { window.isHidden = true }
        tabs.start()
        // "/" sent the phone to the sign-in page.
        tabs.set(.none, from: url("/session/new"))
        tabs.set(menu("main", "/agenda", "/people"), from: url("/session/new"))
        #expect(locations(tabs) == [url("/agenda")])

        tabs.set(.none, from: url("/session/new"))
        tabs.set(menu("main", "/agenda", "/people"), from: url("/people/1"))
        #expect(tabs.selectedIndex == 1)
        #expect(locations(tabs).first == url("/people"))
        #expect(locations(tabs).last == url("/people/1"))
    }

    @Test(arguments: ["clear_all", "refresh", "pop"]) func aTabOpensWhateverItsPathRule(presentation: String) throws {
        let rules = #"{"settings":{},"rules":[{"patterns":["^/$"],"properties":{"presentation":"\#(presentation)"}}]}"#
        Hotwire.config.pathConfiguration.sources = [.data(Data(rules.utf8))]
        defer { Hotwire.config.pathConfiguration.sources = [.data(Data(#"{"settings":{},"rules":[]}"#.utf8))] }
        #expect(Hotwire.config.pathConfiguration.properties(for: url("/"))["presentation"] as? String == presentation)

        let (tabs, window) = controller(defaults())
        defer { window.isHidden = true }
        tabs.start()
        #expect(locations(tabs) == [url("/")])

        tabs.set(menu("main", "/", "/people"), from: url("/"))
        #expect(locations(tabs) == [url("/")])
    }

    @Test func anotherMenuStartsAfreshAndTheSameOneKeepsItsPages() {
        let (tabs, window) = controller(defaults())
        defer { window.isHidden = true }
        tabs.start()
        tabs.set(menu("main", "/agenda", "/people"), from: url("/agenda"))
        let screen = tabs.activeNavigator.rootViewController

        tabs.set(menu("main", "/agenda", "/people"), from: url("/people"))
        #expect(tabs.activeNavigator.rootViewController === screen)

        let renamed = TabsMenu(name: "main", tabs: [.init(title: "Agenda", url: url("/agenda")), .init(title: "Gente", url: url("/people"))])
        tabs.set(renamed, from: url("/agenda"))
        #expect(tabs.activeNavigator.rootViewController === screen)
        #expect(titles(tabs) == ["Agenda", "Gente"])

        tabs.set(menu("admin", "/admin/users", "/admin/plans"), from: url("/admin/users"))
        #expect(tabs.activeNavigator.rootViewController !== screen)
        #expect(locations(tabs) == [url("/admin/users")])
    }

    @Test func theNextLaunchHasTheLastMenu() {
        let defaults = defaults()
        let (first, window) = controller(defaults)
        first.start()
        first.set(menu("main", "/agenda", "/people"), from: url("/agenda"))
        window.isHidden = true

        let (second, other) = controller(defaults)
        defer { other.isHidden = true }
        second.start()
        #expect(titles(second) == ["Tab /agenda", "Tab /people"])
        #expect(!barHidden(second))
        #expect(locations(second) == [url("/agenda")])
    }

    @Test func aPagesMessageReachesItsTabBarController() async throws {
        let (tabs, window) = controller(defaults())
        defer { window.isHidden = true }
        tabs.start()
        let screen = FakeScreen()
        tabs.activeNavigator.rootViewController.setViewControllers([screen], animated: false)
        let bridge = FakeBridge(destination: screen)
        let component = TabsComponent(destination: screen, delegate: bridge)
        defer { withExtendedLifetime(bridge) {} }

        component.didReceive(message: message("tabs", "set", #"{"name":"main","url":"https://example.test/a","tabs":[{"title":"A","url":"https://example.test/a"},{"title":"B","url":"https://example.test/b"}]}"#))
        try await eventually { !tabs.menu.isEmpty }
        #expect(titles(tabs) == ["A", "B"])
    }
}
