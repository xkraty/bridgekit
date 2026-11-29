//
//  MenuComponent.swift
//  Bridgekit
//
//  The native half of "menu": a native menu that opens from an element of
//  the page. The web half is bridgekit--menu (rendered by Bridgekit::Menu);
//  contract in docs/components/menu.md.
//
//  Web → native:
//    "show"  { title?, cancel?, items: [{ title, iosIcon?, selected, destructive? }],
//              rect: { x, y, width, height }, scroll: { x, y } }
//            rect is the anchor's box in CSS px relative to the viewport
//  Native → web, as the reply to that "show":
//    { index }  the chosen item; the web clicks its element. Nothing when
//               the menu is dismissed.
//
//  iOS 17.4+: a transparent button goes over the anchor, in the web view's
//  scrolled content (rect + scroll, × zoom), with the menu as its primary
//  action, and performPrimaryAction() opens it: a real UIMenu that grows
//  out of the element, the items as title-menu's (icons, checkmark, red).
//  The button leaves when the menu closes. Should the menu not open within
//  half a second, the button leaves and the action sheet below shows.
//
//  Before 17.4 UIKit can't open a UIMenu without a touch on a control, so
//  the menu is an action sheet (a popover from the anchor on iPad), with a
//  Cancel button and no icons; the selected item gets a "✓ ".
//

import HotwireNative
import UIKit
import WebKit

public final class MenuComponent: BridgeComponent {
    override public nonisolated class var name: String { "menu" }

    private weak var anchor: MenuAnchor?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "show":
            guard let request: Menu.Request = message.data() else { return }
            show(request, for: message)
        default:
            logger.warning("Unknown menu event: \(message.event)")
        }
    }

    private func show(_ request: Menu.Request, for message: Message) {
        // UIKit throws when it previews a menu from a view off screen.
        guard let webView = delegate?.webView, webView.window != nil else { return }
        anchor?.removeFromSuperview()

        let scrollView = webView.scrollView
        let frame = Menu.frame(for: request, zoomScale: scrollView.zoomScale)
        let onSelect: (Int) -> Void = { [weak self] index in
            self?.reply(with: message.replacing(data: Selection(index: index)))
        }

        if #available(iOS 17.4, *) {
            let anchor = MenuAnchor(frame: frame)
            anchor.menu = Menu.menu(for: request, onSelect: onSelect)
            anchor.showsMenuAsPrimaryAction = true
            scrollView.addSubview(anchor)
            self.anchor = anchor
            anchor.performPrimaryAction()
            // Should a future UIKit not open it, the tap still gets a menu.
            anchor.removeUnlessShown(after: 0.5) { [weak self, weak scrollView] in
                guard let scrollView else { return }
                self?.presentSheet(for: request, from: scrollView, at: frame, onSelect: onSelect)
            }
        } else {
            presentSheet(for: request, from: scrollView, at: frame, onSelect: onSelect)
        }
    }

    private func presentSheet(for request: Menu.Request, from view: UIView, at frame: CGRect, onSelect: @escaping (Int) -> Void) {
        guard let presenter = viewController.map(Confirm.topmost), Confirm.canPresent(from: presenter) else { return }
        let sheet = Menu.sheet(for: request, onSelect: onSelect)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = frame
        presenter.present(sheet, animated: true)
    }
}

/// The UIKit pieces, apart from the component so they can be tested alone.
@MainActor
enum Menu {
    struct Request: Decodable, Equatable {
        struct Box: Decodable, Equatable {
            var x: CGFloat = 0
            var y: CGFloat = 0
            var width: CGFloat = 0
            var height: CGFloat = 0
        }

        struct Scroll: Decodable, Equatable {
            var x: CGFloat = 0
            var y: CGFloat = 0
        }

        var title: String?
        var cancel: String?
        var items: [Picker.Item]
        var rect = Box()
        var scroll = Scroll()

        init(title: String? = nil, cancel: String? = nil, items: [Picker.Item], rect: Box = Box(), scroll: Scroll = Scroll()) {
            self.title = title
            self.cancel = cancel
            self.items = items
            self.rect = rect
            self.scroll = scroll
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decodeIfPresent(String.self, forKey: .title)
            cancel = try container.decodeIfPresent(String.self, forKey: .cancel)
            items = try container.decode([Picker.Item].self, forKey: .items)
            rect = try container.decodeIfPresent(Box.self, forKey: .rect) ?? Box()
            scroll = try container.decodeIfPresent(Scroll.self, forKey: .scroll) ?? Scroll()
        }

        private enum CodingKeys: String, CodingKey {
            case title, cancel, items, rect, scroll
        }
    }

    /// The anchor in the web view's scroll view: the page's coordinates are
    /// the content's, scaled by the zoom.
    static func frame(for request: Request, zoomScale: CGFloat) -> CGRect {
        CGRect(x: (request.rect.x + request.scroll.x) * zoomScale,
               y: (request.rect.y + request.scroll.y) * zoomScale,
               width: max(request.rect.width * zoomScale, 1),
               height: max(request.rect.height * zoomScale, 1))
    }

    static func menu(for request: Request, onSelect: @escaping (Int) -> Void) -> UIMenu {
        let items = TitleMenu.menu(for: request.items, onSelect: onSelect).children
        return UIMenu(title: request.title ?? "", children: items)
    }

    static func sheet(for request: Request, onSelect: @escaping (Int) -> Void) -> UIAlertController {
        let sheet = UIAlertController(title: request.title, message: nil, preferredStyle: .actionSheet)
        for (index, item) in request.items.enumerated() {
            sheet.addAction(UIAlertAction(title: (item.selected ? "✓ " : "") + item.title,
                                          style: item.destructive ? .destructive : .default) { _ in onSelect(index) })
        }
        sheet.addAction(UIAlertAction(title: request.cancel ?? Strings.cancel, style: .cancel))
        return sheet
    }
}

/// The transparent button the menu grows out of. It leaves the web view as
/// soon as the menu closes, so it never takes a tap meant for the page.
final class MenuAnchor: UIButton {
    private(set) var shown = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A safety net: a menu that didn't open mustn't leave an invisible
    /// button over the page.
    func removeUnlessShown(after seconds: TimeInterval, otherwise: @escaping () -> Void = {}) {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard let self, !self.shown, self.superview != nil else { return }
            self.removeFromSuperview()
            otherwise()
        }
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                         willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                         animator: (any UIContextMenuInteractionAnimating)?) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        shown = true
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                         willEndFor configuration: UIContextMenuConfiguration,
                                         animator: (any UIContextMenuInteractionAnimating)?) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        if let animator {
            animator.addCompletion { [weak self] in self?.removeFromSuperview() }
        } else {
            removeFromSuperview()
        }
    }
}
