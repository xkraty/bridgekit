//
//  TabActionComponent.swift
//  Bridgekit
//
//  The native half of "tab-action": the app's one special action as the
//  round button iOS 26 draws apart, trailing the floating tab bar (where
//  Music and the App Store keep Search). The web half is
//  bridgekit--tab-action (rendered by Bridgekit::TabAction); contract in
//  docs/components/tab-action.md.
//
//  Web → native:
//    "connect"    { title, iosIcon?, iosTint?, iosIconSize?, url? }
//    "disconnect" the page no longer asks for it
//  Native → web, as the reply to "connect":
//    {}           tapped; the web clicks its link or button
//
//  On iOS 26, on a screen that shows the tab bar, it is a UISearchTab
//  appended to the tab bar controller's tabs, which is never selected: a tap
//  replies to the visible tab's page, which clicks its link, or, when that
//  page didn't ask, routes the last url through the tab bar controller (a
//  HotwireTabBarController routes it in the selected tab). The tab is shared
//  by every tab's pages: it shows while the screen on top of any tab asks
//  for it, and survives HotwireTabBarController.load(_:), which replaces the
//  tabs, because the new tabs' pages ask again. To see the tap first it sits
//  in front of the tab bar controller's delegate and forwards everything
//  else to it.
//
//  Elsewhere (iOS before 26, a screen without a tab bar or one pushed with
//  the tab bar hidden) it is the fab: a floating button on the screen (see
//  FabComponent).
//

import HotwireNative
import UIKit

public final class TabActionComponent: BridgeComponent {
    override public nonisolated class var name: String { "tab-action" }

    /// What the page asked for, while it shows as the round tab.
    private(set) var request: TabAction.Request?

    /// The fab drawn instead where there is no round tab.
    private var fabShown: TabAction.Request?
    private weak var fab: UIButton?
    private var keyboard: Fab.KeyboardWatcher?

    var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: TabAction.Request = message.data() else { return }
            show(request)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown tab-action event: \(message.event)")
        }
    }

    /// The round tab was tapped while this page is the visible one.
    func tapped() {
        reply(to: "connect")
    }

    private func show(_ request: TabAction.Request) {
        guard let viewController else { return }
        if #available(iOS 26.0, *), let tabBarController = TabActionSlot.tabBarController(showing: viewController) {
            removeFab()
            self.request = request
            TabActionSlot.of(tabBarController).claim(by: self)
        } else {
            leaveTab()
            showFab(request, in: viewController.view)
        }
    }

    private func remove() {
        removeFab()
        leaveTab()
    }

    private func leaveTab() {
        request = nil
        // A screen already out of its tab bar has nothing to release: a slot
        // only counts asks from screens still in its tab bar controller.
        guard #available(iOS 26.0, *), let viewController, let tabBarController = viewController.tabBarController else { return }
        TabActionSlot.of(tabBarController).release(from: viewController)
    }

    private func showFab(_ request: TabAction.Request, in view: UIView) {
        if request == fabShown, let fab, fab.superview === view { return }
        removeFab()

        let button = Fab.button(for: Fab.Request(title: request.title, iosIcon: request.iosIcon)) { [weak self] in
            self?.tapped()
        }
        Fab.place(button, in: view)
        fab = button
        keyboard = Fab.KeyboardWatcher(button: button)
        fabShown = request
    }

    private func removeFab() {
        keyboard = nil
        fab?.removeFromSuperview()
        fab = nil
        fabShown = nil
    }
}

@MainActor
enum TabAction {
    struct Request: Decodable, Equatable {
        let title: String
        var iosIcon: String?
        var iosTint: String?
        var iosIconSize: CGFloat?
        var url: String?

        /// What the round tab looks like: a change to anything else (the
        /// url) keeps the tab as it is.
        var look: Request { Request(title: title, iosIcon: iosIcon, iosTint: iosTint, iosIconSize: iosIconSize) }
    }

    /// The tab's image: the icon, `iosIconSize` points tall when given, and
    /// drawn as is in the asset catalog colour `iosTint` when given (else a
    /// template the tab bar tints). Both looked up in `bundle`, by default
    /// Bridgekit.iconBundle.
    static func image(for request: Request, in bundle: Bundle? = nil) -> UIImage? {
        guard var image = Bridgekit.icon(named: request.iosIcon, in: bundle) else { return nil }
        if let size = request.iosIconSize, size > 0 {
            image = resized(image, height: size)
        }
        if let name = request.iosTint, let color = UIColor(named: name, in: bundle ?? Bridgekit.iconBundle, compatibleWith: nil) {
            return image.withTintColor(color, renderingMode: .alwaysOriginal)
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    private static func resized(_ image: UIImage, height: CGFloat) -> UIImage {
        if image.isSymbolImage {
            return image.applyingSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: height)) ?? image
        }
        guard image.size.height > 0 else { return image }
        let size = CGSize(width: image.size.width * height / image.size.height, height: height)
        return UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// The round tab of one tab bar controller: which pages ask for it, the
/// tab itself, and the delegate in front of the tab bar controller's own.
@available(iOS 26.0, *)
@MainActor
final class TabActionSlot: NSObject, UITabBarControllerDelegate {
    // The slot lives on its tab bar controller, which keeps it (and so the
    // delegate in front, which UIKit holds weakly) alive as long as itself.
    private static let key = UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))

    static func of(_ tabBarController: UITabBarController) -> TabActionSlot {
        if let slot = objc_getAssociatedObject(tabBarController, key) as? TabActionSlot { return slot }
        let slot = TabActionSlot(tabBarController)
        objc_setAssociatedObject(tabBarController, key, slot, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return slot
    }

    /// The tab bar controller whose round tab `viewController` can use: one
    /// built from UITabs that shows its tab bar on that screen.
    static func tabBarController(showing viewController: UIViewController) -> UITabBarController? {
        guard let tabBarController = viewController.tabBarController, !tabBarController.tabs.isEmpty else { return nil }
        // A "tabs" menu without tabs: there is a tab, but no bar.
        if let tabs = tabBarController as? BridgekitTabBarController, tabs.menu.isEmpty { return nil }
        if let stack = viewController.navigationController?.viewControllers,
           let index = stack.firstIndex(of: viewController),
           stack.prefix(index + 1).dropFirst().contains(where: \.hidesBottomBarWhenPushed) {
            return nil
        }
        return tabBarController
    }

    private struct Claim {
        weak var component: TabActionComponent?
    }

    private weak var tabBarController: UITabBarController?
    // Read by responds(to:) and forwardingTarget(for:), which UIKit calls on
    // the main thread but Swift sees as nonisolated.
    private nonisolated(unsafe) weak var forward: (any UITabBarControllerDelegate)?
    private var claims: [Claim] = []
    private(set) var tab: UISearchTab?
    private var shown: TabAction.Request?

    private init(_ tabBarController: UITabBarController) {
        self.tabBarController = tabBarController
    }

    /// `component`'s page asks for the round tab (its `request`). A page
    /// asking again (a restore, a changed attribute) keeps its place; a new
    /// ask is the most recent.
    func claim(by component: TabActionComponent) {
        claims.removeAll { $0.component == nil }
        if !claims.contains(where: { $0.component === component }) {
            claims.append(Claim(component: component))
        }
        refresh()
    }

    /// A page left `viewController`'s web view. One page at a time shows in
    /// a navigation stack's web view, and the message may reach another
    /// screen of the stack than the one that asked, so every ask from that
    /// stack is gone.
    func release(from viewController: UIViewController) {
        let stack = viewController.navigationController
        claims.removeAll { claim in
            guard let other = claim.component?.viewController else { return true }
            return other === viewController || (stack != nil && other.navigationController === stack)
        }
        refresh()
    }

    /// The pages that ask now: on top of their tab's stack, in this tab bar
    /// controller, most recent last.
    private var asking: [TabActionComponent] {
        claims.compactMap(\.component).filter { component in
            guard component.request != nil, let viewController = component.viewController,
                  viewController.tabBarController === tabBarController else { return false }
            return viewController.navigationController.map { $0.topViewController === viewController } ?? true
        }
    }

    private func refresh() {
        claims.removeAll { $0.component == nil }
        if let request = asking.last?.request {
            install(request)
        } else {
            uninstall()
        }
    }

    private func install(_ request: TabAction.Request) {
        guard let tabBarController else { return }
        if tabBarController.delegate !== self {
            forward = tabBarController.delegate
            tabBarController.delegate = self
        }
        if request.look == shown?.look, let tab, tabBarController.tabs.contains(where: { $0 === tab }) {
            shown = request
            return
        }

        let tab = UISearchTab { _ in UIViewController() }
        tab.title = request.title
        tab.image = TabAction.image(for: request)
        tab.accessibilityLabel = request.title
        tabBarController.tabs = tabBarController.tabs.filter { $0 !== self.tab } + [tab]
        self.tab = tab
        shown = request
    }

    /// Takes the tab away and hands the delegate back, so a delegate the
    /// app sets later isn't left behind ours.
    private func uninstall() {
        if let tabBarController {
            if let tab { tabBarController.tabs.removeAll { $0 === tab } }
            if tabBarController.delegate === self { tabBarController.delegate = forward }
        }
        forward = nil
        tab = nil
        shown = nil
    }

    /// A tap on the round tab: the visible tab's page clicks its link if it
    /// asked. The button is shared, so it also shows on a tab whose page
    /// didn't ask (because another tab's did): there the tab bar controller
    /// routes the last url.
    private func act() {
        guard let tabBarController else { return }
        let selected = tabBarController.selectedViewController
        let visible = (selected as? UINavigationController)?.topViewController ?? selected
        if let component = asking.last(where: { $0.viewController === visible }) {
            component.tapped()
        } else if let url = shown?.url.flatMap(URL.init(string:)), let handler = tabBarController as? NavigationHandler {
            handler.route(url, options: nil, parameters: nil)
        }
    }

    // MARK: UITabBarControllerDelegate

    func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        guard tab === self.tab else {
            return forward?.tabBarController?(tabBarController, shouldSelectTab: tab) ?? true
        }
        act()
        return false
    }

    override nonisolated func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || forward?.responds(to: aSelector) == true
    }

    override nonisolated func forwardingTarget(for aSelector: Selector!) -> Any? {
        forward?.responds(to: aSelector) == true ? forward : nil
    }
}
