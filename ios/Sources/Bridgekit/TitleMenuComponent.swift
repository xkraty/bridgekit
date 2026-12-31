//
//  TitleMenuComponent.swift
//  Bridgekit
//
//  The native half of "title-menu": the navigation bar title becomes a
//  dropdown. The web half is bridgekit--title-menu (rendered by
//  Bridgekit::TitleMenu); contract in docs/components/title-menu.md.
//
//  Web → native:
//    "connect"    { title?, placement?: "center" | "leading",
//                   items: [{ title, detail?, iosIcon?, selected, destructive? }] }
//    "disconnect" put the plain title back
//  Native → web, as the reply to "connect":
//    { index }    the chosen item; the web clicks its element
//
//  Drawn as a button (the title and a chevron) in the navigation item's
//  title view that opens a UIMenu: one code path from iOS 15 to 26, whatever
//  the navigation item's style (UINavigationItem.titleMenuProvider, iOS 16+,
//  was left out for that). Centred, the button is the title view. Leading,
//  the title view is a LeadingTitle that fills the bar between its left and
//  right items, with the button against its leading edge: right after the
//  back button, and a long title truncates with an ellipsis before the
//  right items while the chevron stays. (A left bar button item would not:
//  the bar moves a custom item that doesn't fit into its overflow menu
//  whole.) The selected item gets a checkmark, destructive ones are red,
//  icons follow Bridgekit.icon(named:).
//
//  The page resends "connect" on every load and every change to the items,
//  so showing the same menu twice is a no-op, and other items under the same
//  title change in the button that is there: an open menu stays open.
//

import HotwireNative
import UIKit

public final class TitleMenuComponent: BridgeComponent {
    override public nonisolated class var name: String { "title-menu" }

    private var shown: Picker?
    private weak var titleView: UIView?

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
        if picker == shown, let titleView, navigationItem.titleView === titleView { return }

        let menu = TitleMenu.menu(for: picker.items) { [weak self] index in
            self?.reply(to: "connect", with: Selection(index: index))
        }
        let title = picker.title ?? viewController.title ?? ""
        if picker.placement == shown?.placement, let button = shownButton(of: navigationItem), button.accessibilityLabel == title {
            TitleMenu.update(button, menu: menu)
            shown = picker
            return
        }

        let button = TitleMenu.button(title: title, menu: menu)
        let titleView: UIView = switch picker.placement {
        case .center: button
        case .leading: LeadingTitle(button: button)
        }
        navigationItem.titleView = titleView
        self.titleView = titleView
        shown = picker
    }

    private func shownButton(of navigationItem: UINavigationItem) -> UIButton? {
        guard let titleView, navigationItem.titleView === titleView else { return nil }
        return (titleView as? LeadingTitle)?.button ?? titleView as? UIButton
    }

    private func remove() {
        if let titleView, viewController?.navigationItem.titleView === titleView {
            viewController?.navigationItem.titleView = nil
        }
        titleView = nil
        shown = nil
    }
}

/// The title view of a leading title menu: as wide as the bar lets it be,
/// so it fills the space between the left and right items instead of being
/// centred, with the button against its leading edge. The button's title
/// gives way first, so a long one truncates and the chevron stays.
final class LeadingTitle: UIView {
    let button: UIButton

    init(button: UIButton) {
        self.button = button
        super.init(frame: .zero)
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            button.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            button.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            button.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        accessibilityElements = [button]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.layoutFittingExpandedSize.width, height: button.intrinsicContentSize.height)
    }
}

/// The UIKit pieces, apart from the component so they can be tested alone.
@MainActor
enum TitleMenu {
    static func menu(for items: [Picker.Item], onSelect: @escaping (Int) -> Void) -> UIMenu {
        UIMenu(children: items.enumerated().map { index, item in
            UIAction(
                title: item.title,
                subtitle: item.detail,
                image: Bridgekit.icon(named: item.iosIcon),
                attributes: item.destructive ? .destructive : [],
                state: item.selected ? .on : .off
            ) { _ in onSelect(index) }
        })
    }

    /// Also in the menu that is open, if it is.
    static func update(_ button: UIButton, menu: UIMenu) {
        button.menu = menu
        button.contextMenuInteraction?.updateVisibleMenu { _ in menu }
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
