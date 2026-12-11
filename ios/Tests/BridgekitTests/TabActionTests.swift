import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

/// The app's own tab bar delegate, to see what still reaches it.
@available(iOS 18.0, *)
@MainActor
final class RecordingTabBarDelegate: NSObject, UITabBarControllerDelegate {
    private(set) var selected: [String] = []
    var allows = true

    func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        allows
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
        selected.append(selectedTab.identifier)
    }
}

/// A web screen at the root of the one tab of a tab bar built from UITabs.
@available(iOS 26.0, *)
@MainActor
final class TabBarRig {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: TabActionComponent
    let navigation: UINavigationController
    let tabBar = UITabBarController()

    /// Components hold their bridge weakly: the rig keeps the extra ones.
    private var bridges: [FakeBridge] = []

    init() {
        bridge = FakeBridge(destination: screen)
        component = TabActionComponent(destination: screen, delegate: bridge)
        navigation = UINavigationController(rootViewController: screen)
        let navigation = navigation
        tabBar.tabs = [UITab(title: "Agenda", image: nil, identifier: "agenda") { _ in navigation }]
        tabBar.loadViewIfNeeded()
        screen.loadViewIfNeeded()
    }

    var roundTabs: [UISearchTab] { tabBar.tabs.compactMap { $0 as? UISearchTab } }

    /// What HotwireTabBarController.load(_:) does: new tabs (none of ours),
    /// each with a new screen. Returns the new tab's screen's component.
    func reloadTabs() -> TabActionComponent {
        let (next, component) = screenWithComponent()
        let navigation = UINavigationController(rootViewController: next)
        tabBar.tabs = [UITab(title: "Agenda", image: nil, identifier: "agenda") { _ in navigation }]
        tabBar.selectedTab = tabBar.tabs.first
        next.loadViewIfNeeded()
        return component
    }

    /// Another screen pushed on the tab's stack, with its own component.
    func push(hidingTabBar: Bool = false) -> (FakeScreen, TabActionComponent) {
        let (next, component) = screenWithComponent()
        next.hidesBottomBarWhenPushed = hidingTabBar
        navigation.pushViewController(next, animated: false)
        next.loadViewIfNeeded()
        return (next, component)
    }

    func screenWithComponent() -> (FakeScreen, TabActionComponent) {
        let next = FakeScreen()
        let bridge = FakeBridge(destination: next)
        bridges.append(bridge)
        return (next, TabActionComponent(destination: next, delegate: bridge))
    }
}

/// A tab bar controller that routes like HotwireTabBarController, recording where.
@available(iOS 26.0, *)
@MainActor
final class RoutingTabBarController: UITabBarController, @preconcurrency NavigationHandler {
    private(set) var routed: [URL] = []

    func route(_ url: URL, options: VisitOptions?, parameters: [String: Any]?) {
        routed.append(url)
    }

    func route(_ proposal: VisitProposal) {}
}

private let assistant = #"{"title":"Assistant","iosIcon":"sparkles","url":"https://example.test/assistant"}"#

@MainActor
private func buttons(on view: UIView) -> [UIButton] { view.subviews.compactMap { $0 as? UIButton } }

@MainActor
struct TabActionTests {
    @Test func connectAppendsARoundTabNamedWithTheTitle() throws {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        #expect(rig.screen.tabBarController === rig.tabBar)

        rig.component.didReceive(message: message("tab-action", "connect", assistant))

        let tab = try #require(rig.roundTabs.first)
        #expect(rig.tabBar.tabs.count == 2)
        #expect(rig.tabBar.tabs.last === tab)
        #expect(tab.title == "Assistant")
        #expect(tab.accessibilityLabel == "Assistant")
        #expect(tab.image != nil)
        #expect(buttons(on: rig.screen.view).isEmpty)
    }

    @Test func theSameRequestTwiceKeepsTheTabAndAChangeReplacesIt() throws {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        let first = try #require(rig.roundTabs.first)

        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        #expect(rig.roundTabs.count == 1)
        #expect(rig.roundTabs.first === first)

        rig.component.didReceive(message: message("tab-action", "connect", #"{"title":"Help","iosIcon":"questionmark"}"#))
        #expect(rig.roundTabs.count == 1)
        #expect(rig.roundTabs.first !== first)
        #expect(rig.roundTabs.first?.title == "Help")
    }

    @Test func disconnectRemovesIt() {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        rig.component.didReceive(message: message("tab-action", "disconnect"))

        #expect(rig.roundTabs.isEmpty)
        #expect(rig.tabBar.tabs.count == 1)
    }

    @Test func aTapRepliesAndNeverSelectsTheTab() async throws {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        let tab = try #require(rig.roundTabs.first)

        let selects = rig.tabBar.delegate?.tabBarController?(rig.tabBar, shouldSelectTab: tab)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(selects == false)
        #expect(rig.bridge.replies.last?.event == "connect")
    }

    @Test func theAppsOwnDelegateStillHearsEverythingElse() throws {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        let appDelegate = RecordingTabBarDelegate()
        appDelegate.allows = false
        rig.tabBar.delegate = appDelegate
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        let agenda = try #require(rig.tabBar.tabs.first)

        #expect(rig.tabBar.delegate !== appDelegate)
        #expect(rig.tabBar.delegate?.tabBarController?(rig.tabBar, shouldSelectTab: agenda) == false)
        rig.tabBar.delegate?.tabBarController?(rig.tabBar, didSelectTab: agenda, previousTab: nil)
        #expect(appDelegate.selected == ["agenda"])
    }

    @Test func aNewUrlAloneKeepsTheTab() throws {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        let first = try #require(rig.roundTabs.first)

        rig.component.didReceive(message: message("tab-action", "connect", #"{"title":"Assistant","iosIcon":"sparkles","url":"https://example.test/other"}"#))

        #expect(rig.roundTabs.first === first)
    }

    @Test func goingAwayHandsTheDelegateBack() {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        let appDelegate = RecordingTabBarDelegate()
        rig.tabBar.delegate = appDelegate
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        #expect(rig.tabBar.delegate !== appDelegate)

        rig.component.didReceive(message: message("tab-action", "disconnect"))

        #expect(rig.tabBar.delegate === appDelegate)
    }

    @Test func aTabWhosePageDidntAskStillShowsItAndATapRoutesTheUrl() async throws {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        let router = RoutingTabBarController()
        let (asker, askerComponent) = rig.screenWithComponent()
        let (other, _) = rig.screenWithComponent()
        let askerNavigation = UINavigationController(rootViewController: asker)
        let otherNavigation = UINavigationController(rootViewController: other)
        router.tabs = [
            UITab(title: "Agenda", image: nil, identifier: "agenda") { _ in askerNavigation },
            UITab(title: "Clientes", image: nil, identifier: "clientes") { _ in otherNavigation }
        ]
        router.loadViewIfNeeded()
        askerComponent.didReceive(message: message("tab-action", "connect", assistant))
        router.selectedTab = router.tabs[1]
        let tab = try #require(router.tabs.compactMap { $0 as? UISearchTab }.first)

        #expect(router.delegate?.tabBarController?(router, shouldSelectTab: tab) == false)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(router.routed == [URL(string: "https://example.test/assistant")!])
    }

    @Test func newTabsGetItBackWhenAPageAsksAgain() {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        let next = rig.reloadTabs()
        #expect(rig.roundTabs.isEmpty)

        next.didReceive(message: message("tab-action", "connect", assistant))

        #expect(rig.roundTabs.count == 1)
        #expect(rig.tabBar.tabs.count == 2)
    }

    @Test func aScreenPushedOverTheOneThatAskedDropsIt() {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        rig.component.didReceive(message: message("tab-action", "connect", assistant))
        let (_, next) = rig.push()

        // The old page's "disconnect" reaches the screen that now holds the web view.
        next.didReceive(message: message("tab-action", "disconnect"))

        #expect(rig.roundTabs.isEmpty)
    }

    @Test func aPushedScreenWithTheTabBarHiddenGetsAFab() throws {
        guard #available(iOS 26.0, *) else { return }
        let rig = TabBarRig()
        let (screen, component) = rig.push(hidingTabBar: true)

        component.didReceive(message: message("tab-action", "connect", assistant))

        #expect(rig.roundTabs.isEmpty)
        #expect(try #require(buttons(on: screen.view).first).accessibilityLabel == "Assistant")
    }

    @Test func withoutATabBarItIsAFabUntilDisconnect() throws {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = TabActionComponent(destination: screen, delegate: bridge)
        screen.loadViewIfNeeded()

        component.didReceive(message: message("tab-action", "connect", assistant))
        let button = try #require(buttons(on: screen.view).first)
        #expect(button.accessibilityLabel == "Assistant")

        component.didReceive(message: message("tab-action", "connect", assistant))
        #expect(buttons(on: screen.view).count == 1)

        component.didReceive(message: message("tab-action", "disconnect"))
        #expect(buttons(on: screen.view).isEmpty)
    }

    @Test func aTintDrawsTheIconAsIsAtTheGivenSize() throws {
        let request = TabAction.Request(title: "Assistant", iosIcon: "person", iosTint: "tint", iosIconSize: 30)
        let image = try #require(TabAction.image(for: request, in: .module))

        #expect(image.size.height == 30)
        #expect(image.renderingMode == .alwaysOriginal)
    }

    @Test func withoutATintTheTabBarTintsIt() throws {
        let image = try #require(TabAction.image(for: TabAction.Request(title: "Assistant", iosIcon: "sparkles"), in: .module))

        #expect(image.renderingMode == .alwaysTemplate)
    }
}
