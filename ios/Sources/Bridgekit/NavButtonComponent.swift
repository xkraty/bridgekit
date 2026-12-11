//
//  NavButtonComponent.swift
//  Bridgekit
//
//  The native half of "nav-button": native buttons in the navigation bar,
//  up to two a side. The web half is bridgekit--nav-button (rendered by
//  Bridgekit::NavButtons); contract in docs/components/nav-button.md.
//
//  Web → native:
//    "connect"    { buttons: [{ title, iosIcon?, side: "left" | "right", enabled }] }
//    "disconnect" remove the buttons
//  Native → web, as the reply to "connect":
//    { index }    the tapped button; the web clicks its element
//
//  UIBarButtonItems: the icon (Bridgekit.icon(named:)) with the title as
//  its VoiceOver label, or the title as text. Buttons read left to right in
//  the page's order on both sides. Left buttons sit beside the back button
//  (leftItemsSupplementBackButton). Items other code put in the bar stay;
//  disconnect removes only this component's. Showing the same buttons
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
            NavButtons.item(for: button) { [weak self] in
                self?.reply(to: "connect", with: Selection(index: index))
            }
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
        var color: String?

        init(title: String, iosIcon: String? = nil, side: Side = .right, enabled: Bool = true, color: String? = nil) {
            self.title = title
            self.iosIcon = iosIcon
            self.side = side
            self.enabled = enabled
            self.color = color
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            iosIcon = try container.decodeIfPresent(String.self, forKey: .iosIcon)
            side = (try? container.decodeIfPresent(Side.self, forKey: .side)) ?? .right
            enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
            color = try? container.decodeIfPresent(String.self, forKey: .color)
        }

        private enum CodingKeys: String, CodingKey {
            case title, iosIcon, side, enabled, color
        }
    }

    let buttons: [Button]

    @MainActor
    static func item(for button: Button, onTap: @escaping () -> Void) -> UIBarButtonItem {
        let image = Bridgekit.icon(named: button.iosIcon)
        let item = UIBarButtonItem(title: image == nil ? button.title : nil, image: image,
                                   primaryAction: UIAction(title: button.title, image: image) { _ in onTap() })
        item.isEnabled = button.enabled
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
