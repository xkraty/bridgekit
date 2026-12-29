//
//  ToolbarComponent.swift
//  Bridgekit
//
//  The native half of "toolbar": native buttons in a bar along the bottom
//  of the screen. The web half is bridgekit--toolbar (rendered by
//  Bridgekit::Toolbar); contract in docs/components/toolbar.md.
//
//  Web → native:
//    "connect"    { more, items: [{ title, iosIcon?, placement: "bar" | "primary" | "more", enabled, label?, destructive? }] }
//    "disconnect" remove the toolbar
//  Native → web, as the reply to "connect":
//    { index }    the tapped item; the web clicks its element
//
//  The navigation controller's own toolbar, with the screen's toolbarItems:
//  the bar items, then a "⋯" holding the more items as a UIMenu, then a
//  flexible space and the primary item. On iOS 26 the items before the
//  space share one Liquid Glass group and the primary one gets its own, as
//  in Mail. A label button shows its title as text instead of its icon: a
//  bar button is one or the other, never both. The "⋯" is always an icon.
//  The toolbar shows while this screen is on top and hides when it goes,
//  so a screen without one never inherits it. It belongs to a screen
//  whose tab bar is hidden (Hotwire.config.hideTabBarWhenPushed, or a modal):
//  with a tab bar showing, it sits above it. Showing the same items twice
//  is a no-op.
//

import HotwireNative
import UIKit

public final class ToolbarComponent: BridgeComponent {
    override public nonisolated class var name: String { "toolbar" }

    private var shown: Toolbar?
    private var items: [UIBarButtonItem] = []

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let toolbar: Toolbar = message.data() else { return }
            show(toolbar)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown toolbar event: \(message.event)")
        }
    }

    override public func onViewWillAppear() {
        if !items.isEmpty { viewController?.updateBottomBar() }
    }

    override public func onViewWillDisappear() {
        if !items.isEmpty { viewController?.leaveBottomBar() }
    }

    private func show(_ toolbar: Toolbar) {
        guard let viewController else { return }
        if toolbar == shown, !items.isEmpty, viewController.bottomBarButtons.elementsEqual(items, by: ===) {
            viewController.updateBottomBar()
            return
        }

        items = Toolbar.items(for: toolbar) { [weak self] index in
            self?.reply(to: "connect", with: Selection(index: index))
        }
        viewController.setBottomBarButtons(items, animated: shown != nil)
        shown = toolbar
    }

    private func remove() {
        guard let viewController, !items.isEmpty else { return }
        if viewController.bottomBarButtons.elementsEqual(items, by: ===) {
            viewController.setBottomBarButtons([], animated: false)
        }
        items = []
        shown = nil
    }
}

/// The data of "connect", and the UIKit pieces.
struct Toolbar: Decodable, Equatable {
    enum Placement: String, Decodable {
        case bar, primary, more
    }

    struct Item: Decodable, Equatable {
        let title: String
        var iosIcon: String?
        var placement: Placement = .bar
        var enabled = true
        var label = false
        var destructive = false
        var color: String?

        init(title: String, iosIcon: String? = nil, placement: Placement = .bar, enabled: Bool = true,
             label: Bool = false, destructive: Bool = false, color: String? = nil) {
            self.color = color
            self.title = title
            self.iosIcon = iosIcon
            self.placement = placement
            self.enabled = enabled
            self.label = label
            self.destructive = destructive
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            iosIcon = try container.decodeIfPresent(String.self, forKey: .iosIcon)
            placement = (try? container.decodeIfPresent(Placement.self, forKey: .placement)) ?? .bar
            enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
            label = try container.decodeIfPresent(Bool.self, forKey: .label) ?? false
            destructive = try container.decodeIfPresent(Bool.self, forKey: .destructive) ?? false
            color = try? container.decodeIfPresent(String.self, forKey: .color)
        }

        private enum CodingKeys: String, CodingKey {
            case title, iosIcon, placement, enabled, label, destructive, color
        }
    }

    var more = "More"
    let items: [Item]

    init(more: String = "More", items: [Item]) {
        self.more = more
        self.items = items
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        more = try container.decodeIfPresent(String.self, forKey: .more) ?? "More"
        items = try container.decode([Item].self, forKey: .items)
    }

    private enum CodingKeys: String, CodingKey {
        case more, items
    }

    static let moreIcon = "ellipsis"

    /// The toolbar's items, left to right. `onSelect` gets the tapped item's
    /// index in `toolbar.items`.
    @MainActor
    static func items(for toolbar: Toolbar, onSelect: @escaping (Int) -> Void) -> [UIBarButtonItem] {
        let indexed = Array(toolbar.items.enumerated())
        let bar = indexed.filter { $0.element.placement == .bar }.map { entry in
            button(entry.element) { onSelect(entry.offset) }
        }
        let more = indexed.filter { $0.element.placement == .more }
        let primary = indexed.first { $0.element.placement == .primary }

        var items = bar
        if !more.isEmpty {
            let actions = more.map { index, item in
                var attributes: UIMenuElement.Attributes = []
                if item.destructive { attributes.insert(.destructive) }
                if !item.enabled { attributes.insert(.disabled) }
                return UIAction(title: item.title, image: Bridgekit.icon(named: item.iosIcon), attributes: attributes) { _ in onSelect(index) }
            }
            let button = UIBarButtonItem(title: nil, image: UIImage(systemName: moreIcon), menu: UIMenu(children: actions))
            button.accessibilityLabel = toolbar.more
            items.append(button)
        }
        if let primary {
            let space = UIBarButtonItem.flexibleSpace()
            space.tag = UIViewController.primarySpaceTag
            items.append(space)
            items.append(button(primary.element) { onSelect(primary.offset) })
        }
        return items
    }

    @MainActor
    private static func button(_ item: Item, onTap: @escaping () -> Void) -> UIBarButtonItem {
        let image = Bridgekit.icon(named: item.iosIcon)
        let showsTitle = item.label || image == nil
        let button = UIBarButtonItem(title: showsTitle ? item.title : nil, image: showsTitle ? nil : image,
                                     primaryAction: UIAction(title: item.title, image: image) { _ in onTap() })
        button.isEnabled = item.enabled
        button.accessibilityLabel = item.title
        button.tintColor = Bridgekit.tint(item.color)
        return button
    }
}
