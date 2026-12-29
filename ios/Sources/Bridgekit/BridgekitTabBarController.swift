//
//  BridgekitTabBarController.swift
//  Bridgekit
//
//  A tab bar whose tabs come from Rails: up to five, a different menu per
//  state (signed in, admin), or none, for a landing or sign-in page. The
//  native half of "tabs"; contract in docs/components/tabs.md. The app makes
//  it the window's root:
//
//      let tabs = BridgekitTabBarController(url: rootURL, navigatorDelegate: self)
//      window?.rootViewController = tabs
//      tabs.start()
//
//  It is Hotwire Native's HotwireTabBarController, loaded again for each
//  menu, so every tab of a new menu starts at its first page. No tabs is one
//  tab with the bar hidden. The last menu is kept on the phone, so the next
//  launch shows its tabs at once; the first launch has none.
//

import HotwireNative
import UIKit

open class BridgekitTabBarController: HotwireTabBarController {
    private struct Saved: Codable {
        let url: URL
        let menu: TabsMenu
    }

    static let key = "bridgekit.tabs"

    private let url: URL
    private let defaults: UserDefaults
    private(set) var menu = TabsMenu.none

    /// The first page of the no-tabs state that said so: the landing or
    /// sign-in page, which `url` may have redirected to.
    private var landing: URL?

    /// `url` is where the app opens while it has no tabs: the first launch,
    /// or after signing out.
    public init(url: URL, navigatorDelegate: NavigatorDelegate? = nil, defaults: UserDefaults = .standard) {
        self.url = url
        self.defaults = defaults
        super.init(navigatorDelegate: TabStarter(navigatorDelegate), lazyLoadTabs: true)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("Use init(url:navigatorDelegate:defaults:) instead.")
    }

    /// Loads the last menu, or `url` without a tab bar. Call it once, with
    /// the controller in the window.
    public func start() {
        show(saved ?? .none, page: nil)
    }

    /// A page said which menu the app has. Nothing happens while it stays the same.
    func set(_ next: TabsMenu, from page: URL) {
        switch menu.change(to: next) {
        case .none:
            if next.isEmpty && landing == nil { landing = page }
        case .relabel:
            menu = next
            save()
            relabel()
        case .swap:
            show(next, page: page)
            save()
        }
    }

    /// Whether `viewController` is a screen of the selected tab, its modals
    /// included. Only those pages set the menu.
    func isActive(_ viewController: UIViewController) -> Bool {
        guard let stack = viewController.navigationController else { return false }
        return stack === activeNavigator.rootViewController || stack === activeNavigator.modalRootViewController
    }

    /// The controller `viewController` is in, from inside a modal too.
    static func containing(_ viewController: UIViewController) -> BridgekitTabBarController? {
        var current: UIViewController? = viewController
        while let controller = current {
            if let tabs = controller as? BridgekitTabBarController { return tabs }
            current = controller.parent ?? controller.presentingViewController
        }
        return nil
    }

    private func show(_ next: TabsMenu, page: URL?) {
        // A modal belongs to a screen that is about to go.
        if presentedViewController != nil { dismiss(animated: false) }

        // The no-tabs state's own first page doesn't follow into the tabs:
        // after signing in it may be refreshed before the next page opens.
        let left = menu.isEmpty ? [url, landing].compactMap { $0 } : []
        menu = next
        landing = next.isEmpty ? page : nil
        if next.isEmpty {
            load([HotwireTab(title: "", image: nil, url: page ?? url)])
        } else {
            load(next.tabs.map { HotwireTab(title: $0.title, image: Bridgekit.icon(named: $0.iosIcon), url: $0.url) })
        }
        hideTabBar(next.isEmpty)

        let start = page.flatMap { next.isEmpty ? nil : next.start(for: $0) }
        select(start?.index ?? 0)
        // A page that isn't a tab's own first page (where someone was going
        // when asked to sign in) opens on top of its tab.
        if let page, let start, !start.exact, !left.contains(where: { TabsMenu.same($0, page) }) { activeNavigator.route(page) }
    }

    private func select(_ index: Int) {
        if #available(iOS 18.0, *) {
            selectedTab = tabs[index]
        } else {
            selectedIndex = index
        }
        // Selecting from code doesn't tell the delegate, which starts a tab.
        if activeNavigator.rootViewController.viewControllers.isEmpty { activeNavigator.start() }
    }

    private func hideTabBar(_ hidden: Bool) {
        if #available(iOS 18.0, *) {
            setTabBarHidden(hidden, animated: false)
        } else {
            tabBar.isHidden = hidden
        }
    }

    private func relabel() {
        for (index, tab) in menu.tabs.enumerated() {
            let image = Bridgekit.icon(named: tab.iosIcon)
            if #available(iOS 18.0, *) {
                tabs[index].title = tab.title
                tabs[index].image = image
            } else {
                viewControllers?[index].tabBarItem.title = tab.title
                viewControllers?[index].tabBarItem.image = image
            }
        }
    }

    // Kept with `url`: a build for another server starts without a menu.
    private var saved: TabsMenu? {
        guard let data = defaults.data(forKey: Self.key),
              let saved = try? JSONDecoder().decode(Saved.self, from: data), saved.url == url else { return nil }
        return saved.menu
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(Saved(url: url, menu: menu)), forKey: Self.key)
    }
}

/// The app's navigator delegate, with one fix on the way: a tab's first page
/// always opens. A path rule that clears, pops or refreshes the stack
/// ("presentation": "clear_all" on "^/$", say) adds no screen, so in a tab
/// that has none yet Hotwire Native would leave it blank.
@MainActor
final class TabStarter: @preconcurrency NavigatorDelegate {
    private final class Default: NavigatorDelegate {}

    private let app: NavigatorDelegate

    init(_ app: NavigatorDelegate?) {
        self.app = app ?? Default()
    }

    func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
        let blank = navigator.rootViewController.viewControllers.isEmpty && navigator.modalRootViewController.viewControllers.isEmpty
        guard blank, [.clearAll, .pop, .refresh].contains(proposal.presentation) else {
            return app.handle(proposal: proposal, from: navigator)
        }
        var properties = proposal.properties
        properties["presentation"] = nil
        navigator.route(VisitProposal(url: proposal.url, options: proposal.options, properties: properties, parameters: proposal.parameters))
        return .reject
    }

    func visitableDidFailRequest(_ visitable: Visitable, error: HotwireNativeError, retryHandler: RetryBlock?) {
        app.visitableDidFailRequest(visitable, error: error, retryHandler: retryHandler)
    }

    func didReceiveAuthenticationChallenge(_ challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        app.didReceiveAuthenticationChallenge(challenge, completionHandler: completionHandler)
    }

    func formSubmissionDidStart(to url: URL) { app.formSubmissionDidStart(to: url) }
    func formSubmissionDidFinish(at url: URL) { app.formSubmissionDidFinish(at: url) }
    func requestDidFinish(at url: URL) { app.requestDidFinish(at: url) }
}
