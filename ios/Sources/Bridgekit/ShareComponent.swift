//
//  ShareComponent.swift
//  Bridgekit
//
//  The native half of "share": a share button in the navigation bar, or the
//  share sheet on its own. The web half is bridgekit--share; contract in
//  docs/components/share.md. Based on the share component of
//  joemasilotti/bridge-components (MIT, see THIRD_PARTY_NOTICES.md).
//
//  Web → native:
//    "connect"     { url, color? }  a share button at the right of the bar
//    "share"       { url }          the share sheet now, without a button
//    "disconnect"  {}               the button goes
//
//  The button joins whatever else is on the right (nav-button's buttons
//  stay) and takes the page's color, else the app's (Bridgekit.tint).
//

import HotwireNative
import UIKit

public final class ShareComponent: BridgeComponent {
    override public nonisolated class var name: String { "share" }

    private var item: UIBarButtonItem?
    private var shown: Share.Request?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: Share.Request = message.data(), request.link != nil else { return }
            show(request)
        case "share":
            guard let request: Share.Request = message.data(), let link = request.link else { return }
            present(link)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown share event: \(message.event)")
        }
    }

    private func show(_ request: Share.Request) {
        guard let navigationItem = viewController?.navigationItem else { return }
        if request == shown, let item, navigationItem.rightBarButtonItems?.contains(where: { $0 === item }) == true { return }
        remove()

        let item = Share.item(for: request) { [weak self] in
            guard let link = self?.shown?.link else { return }
            self?.present(link)
        }
        navigationItem.rightBarButtonItems = (navigationItem.rightBarButtonItems ?? []) + [item]
        self.item = item
        shown = request
    }

    private func remove() {
        if let item, let navigationItem = viewController?.navigationItem {
            navigationItem.rightBarButtonItems = navigationItem.rightBarButtonItems?.filter { $0 !== item }
        }
        item = nil
        shown = nil
    }

    private func present(_ link: URL) {
        guard let viewController else { return }
        let sheet = UIActivityViewController(activityItems: [link], applicationActivities: nil)
        // An iPad shows it as a popover from the button, or the bar.
        sheet.popoverPresentationController?.barButtonItem = item
        sheet.popoverPresentationController?.sourceView = viewController.view
        viewController.present(sheet, animated: true)
    }
}

@MainActor
enum Share {
    struct Request: Decodable, Equatable {
        let url: String
        var color: String?

        var link: URL? { URL(string: url) }
    }

    static func item(for request: Request, onTap: @escaping () -> Void) -> UIBarButtonItem {
        let image = UIImage(systemName: "square.and.arrow.up")
        let item = UIBarButtonItem(title: nil, image: image,
                                   primaryAction: UIAction(title: Strings.share, image: image) { _ in onTap() })
        item.accessibilityLabel = Strings.share
        item.tintColor = Bridgekit.tint(request.color)
        return item
    }
}
