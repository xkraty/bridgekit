// The native half of "subtitle": a line under the screen's title. The web
// half is bridgekit--subtitle (rendered by Bridgekit::Subtitle); contract in
// docs/components/subtitle.md.
//
// Web → native:
//   "connect"    { subtitle }
//   "disconnect" the subtitle goes
// No reply.
//
// UINavigationItem.subtitle, new in iOS 26 (and the large title's
// largeSubtitle). Before iOS 26 there is no subtitle in the bar, and a
// custom title view would fight title-menu, segments and logo for the same
// place, so the title shows alone.

import HotwireNative
import UIKit

public final class SubtitleComponent: BridgeComponent {
    override public nonisolated class var name: String { "subtitle" }

    private var shown: String?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: NavigationSubtitle.Request = message.data() else { return }
            show(request.subtitle)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown subtitle event: \(message.event)")
        }
    }

    private func show(_ subtitle: String) {
        guard let navigationItem = viewController?.navigationItem else { return }
        NavigationSubtitle.set(subtitle, on: navigationItem)
        shown = subtitle
    }

    private func remove() {
        guard let shown, let navigationItem = viewController?.navigationItem else { return }
        if NavigationSubtitle.get(navigationItem) == shown { NavigationSubtitle.set(nil, on: navigationItem) }
        self.shown = nil
    }
}

@MainActor
enum NavigationSubtitle {
    struct Request: Decodable, Equatable {
        let subtitle: String
    }

    static func set(_ subtitle: String?, on navigationItem: UINavigationItem) {
        guard #available(iOS 26.0, *) else { return }
        navigationItem.subtitle = subtitle
        navigationItem.largeSubtitle = subtitle
    }

    static func get(_ navigationItem: UINavigationItem) -> String? {
        guard #available(iOS 26.0, *) else { return nil }
        return navigationItem.subtitle
    }
}
