//
//  NavButtonComponent.swift
//  Bridgekit
//
//  The native half of "nav-button": native buttons in the navigation bar,
//  up to three a side. The web half is bridgekit--nav-button (rendered by
//  Bridgekit::NavButtons); contract in docs/components/nav-button.md.
//
//  Web → native:
//    "connect"    { buttons: [{ title, iosIcon?, side: "left" | "right", enabled, selected?,
//                   items?: [{ title, iosIcon?, destructive? }] }] }
//    "disconnect" remove the buttons
//  Native → web, as the reply to "connect":
//    { index }       the tapped button; the web clicks its element
//    { index, item } a menu button's chosen item; the web clicks the item's element
//
//  UIBarButtonItems: the icon (Bridgekit.icon(named:)) with the title as
//  its VoiceOver label, or the title as text. Buttons read left to right in
//  the page's order on both sides. Left buttons sit beside the back button
//  (leftItemsSupplementBackButton). Items other code put in the bar stay;
//  disconnect removes only this component's. A button with items opens a
//  UIMenu of them from itself (destructive ones in red). Showing the same buttons
//  twice is a no-op.
//

import HotwireNative
import UIKit

public final class NavButtonComponent: BridgeComponent {
    override public nonisolated class var name: String { "nav-button" }

    private var shown: NavButtons?
    private var items: [UIBarButtonItem] = []

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let buttons: NavButtons = message.data() else { return }
            show(buttons)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown nav-button event: \(message.event)")
        }
    }

    private func show(_ buttons: NavButtons) {
        guard let navigationItem = viewController?.navigationItem else { return }
        if buttons == shown, !items.isEmpty, NavButtons.installed(items, in: navigationItem) { return }
        remove()

        let items = buttons.buttons.enumerated().map { index, button in
            NavButtons.item(for: button, onTap: { [weak self] in
                self?.reply(to: "connect", with: Selection(index: index))
            }, onChoose: { [weak self] item in
                self?.reply(to: "connect", with: NavButtons.Choice(index: index, item: item))
            })
        }
        let left = zip(buttons.buttons, items).filter { $0.0.side == .left }.map(\.1)
        let right = zip(buttons.buttons, items).filter { $0.0.side == .right }.map(\.1)

        if !left.isEmpty {
            navigationItem.leftItemsSupplementBackButton = true
            navigationItem.leftBarButtonItems = (navigationItem.leftBarButtonItems ?? []) + left
        }
        if !right.isEmpty {
            // rightBarButtonItems run right to left.
            navigationItem.rightBarButtonItems = right.reversed() + (navigationItem.rightBarButtonItems ?? [])
        }
        self.items = items
        shown = buttons
    }

    private func remove() {
        if let navigationItem = viewController?.navigationItem, !items.isEmpty {
            navigationItem.leftBarButtonItems = navigationItem.leftBarButtonItems?.filter { item in !items.contains { $0 === item } }
            navigationItem.rightBarButtonItems = navigationItem.rightBarButtonItems?.filter { item in !items.contains { $0 === item } }
        }
        items = []
        shown = nil
    }
}

/// The data of "connect", and the UIKit pieces.
struct NavButtons: Decodable, Equatable {
    enum Side: String, Decodable {
        case left, right
    }

    struct Button: Decodable, Equatable {
        let title: String
        var iosIcon: String?
        var side: Side = .right
        var enabled = true
        /// On, among buttons that switch what the screen shows.
        var selected = false
        var color: String?
        /// A menu button's items; empty for a plain button.
        var items: [MenuItem] = []

        init(title: String, iosIcon: String? = nil, side: Side = .right, enabled: Bool = true, selected: Bool = false, color: String? = nil,
             items: [MenuItem] = []) {
            self.title = title
            self.iosIcon = iosIcon
            self.side = side
            self.enabled = enabled
            self.selected = selected
            self.color = color
            self.items = items
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            iosIcon = try container.decodeIfPresent(String.self, forKey: .iosIcon)
            side = (try? container.decodeIfPresent(Side.self, forKey: .side)) ?? .right
            enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
            selected = try container.decodeIfPresent(Bool.self, forKey: .selected) ?? false
            color = try? container.decodeIfPresent(String.self, forKey: .color)
            items = (try? container.decodeIfPresent([MenuItem].self, forKey: .items)) ?? []
        }

        private enum CodingKeys: String, CodingKey {
            case title, iosIcon, side, enabled, selected, color, items
        }
    }

    struct MenuItem: Decodable, Equatable {
        let title: String
        var iosIcon: String?
        var destructive = false

        init(title: String, iosIcon: String? = nil, destructive: Bool = false) {
            self.title = title
            self.iosIcon = iosIcon
            self.destructive = destructive
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            iosIcon = try container.decodeIfPresent(String.self, forKey: .iosIcon)
            destructive = try container.decodeIfPresent(Bool.self, forKey: .destructive) ?? false
        }

        private enum CodingKeys: String, CodingKey {
            case title, iosIcon, destructive
        }
    }

    /// The reply to "connect" for a menu button's chosen item.
    struct Choice: Encodable, Equatable {
        let index: Int
        let item: Int
    }

    let buttons: [Button]

    @MainActor
    static func item(for button: Button, onTap: @escaping () -> Void,
                     onChoose: @escaping (Int) -> Void = { _ in }) -> UIBarButtonItem {
        let image = Bridgekit.icon(named: button.iosIcon)
        let item: UIBarButtonItem
        if button.items.isEmpty {
            item = UIBarButtonItem(title: image == nil ? button.title : nil, image: image,
                                   primaryAction: UIAction(title: button.title, image: image) { _ in onTap() })
        } else {
            let actions = button.items.enumerated().map { position, choice in
                UIAction(title: choice.title, image: Bridgekit.icon(named: choice.iosIcon),
                         attributes: choice.destructive ? .destructive : []) { _ in onChoose(position) }
            }
            item = UIBarButtonItem(title: image == nil ? button.title : nil, image: image, menu: UIMenu(children: actions))
        }
        item.isEnabled = button.enabled
        item.isSelected = button.selected
        item.accessibilityLabel = button.title
        item.tintColor = Bridgekit.tint(button.color)
        return item
    }

    @MainActor
    static func installed(_ items: [UIBarButtonItem], in navigationItem: UINavigationItem) -> Bool {
        let bar = (navigationItem.leftBarButtonItems ?? []) + (navigationItem.rightBarButtonItems ?? [])
        return items.allSatisfy { item in bar.contains { $0 === item } }
    }
}
