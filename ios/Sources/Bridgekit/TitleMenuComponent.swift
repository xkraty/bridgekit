//
//  TitleMenuComponent.swift
//  Bridgekit
//
//  The native half of "title-menu": the navigation bar title becomes a
//  dropdown. The web half is bridgekit--title-menu (rendered by
//  Bridgekit::TitleMenu); contract in docs/components/title-menu.md.
//
//  Web → native:
//    "connect"    { title?, items: [{ title, iosIcon?, selected, destructive? }] }
//    "disconnect" put the plain title back
//  Native → web, as the reply to "connect":
//    { index }    the chosen item; the web clicks its element
//
//  Drawn as a button in the navigation item's title view that opens a
//  UIMenu: one code path from iOS 15 to 26, whatever the navigation item's
//  style (UINavigationItem.titleMenuProvider, iOS 16+, was left out for
//  that). The selected item gets a checkmark, destructive ones are red,
//  icons follow Bridgekit.icon(named:).
//
//  The page resends "connect" on every load and every change to the items,
//  so showing the same menu twice is a no-op.
//

import HotwireNative
import UIKit

public final class TitleMenuComponent: BridgeComponent {
    override public nonisolated class var name: String { "title-menu" }

    private var shown: Picker?
    private weak var button: UIButton?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let picker: Picker = message.data() else { return }
            show(picker)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown title-menu event: \(message.event)")
        }
    }

    private func show(_ picker: Picker) {
        guard let viewController else { return }
        let navigationItem = viewController.navigationItem
        if picker == shown, let button, navigationItem.titleView === button { return }

        let menu = TitleMenu.menu(for: picker.items) { [weak self] index in
            self?.reply(to: "connect", with: Selection(index: index))
        }
        let button = TitleMenu.button(title: picker.title ?? viewController.title ?? "", menu: menu)
        navigationItem.titleView = button
        self.button = button
        shown = picker
    }

    private func remove() {
        if let button, viewController?.navigationItem.titleView === button {
            viewController?.navigationItem.titleView = nil
        }
        button = nil
        shown = nil
    }
}

/// The UIKit pieces, apart from the component so they can be tested alone.
@MainActor
enum TitleMenu {
    static func menu(for items: [Picker.Item], onSelect: @escaping (Int) -> Void) -> UIMenu {
        UIMenu(children: items.enumerated().map { index, item in
            UIAction(
                title: item.title,
                image: Bridgekit.icon(named: item.iosIcon),
                attributes: item.destructive ? .destructive : [],
                state: item.selected ? .on : .off
            ) { _ in onSelect(index) }
        })
    }

    static func button(title: String, menu: UIMenu) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.image = UIImage(
            systemName: "chevron.down",
            withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote, scale: .small)
                .applying(UIImage.SymbolConfiguration(weight: .semibold))
        )
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 4
        configuration.baseForegroundColor = .label
        configuration.titleLineBreakMode = .byTruncatingTail
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.preferredFont(forTextStyle: .headline)
            return attributes
        }

        let button = UIButton(configuration: configuration)
        button.menu = menu
        button.showsMenuAsPrimaryAction = true
        button.accessibilityLabel = title
        button.accessibilityTraits.insert(.header)
        return button
    }
}
