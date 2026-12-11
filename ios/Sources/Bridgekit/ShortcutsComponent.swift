//
//  ShortcutsComponent.swift
//  Bridgekit
//
//  The native half of "shortcuts": the app icon's quick actions (a long
//  press on the home screen), set from the page. The web half is
//  bridgekit--shortcuts (rendered by Bridgekit::Shortcuts); contract in
//  docs/components/shortcuts.md.
//
//  Web → native:
//    "set"  { items: [{ title, url, subtitle?, icon? }] }  at most 4; [] clears
//  No reply.
//
//  A tapped shortcut reaches the app's scene delegate, which routes it:
//
//      func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
//          guard let url = ShortcutsComponent.url(for: shortcutItem) else { return false }
//          navigator.route(url)
//          return true
//      }
//
//  and, for a cold launch, connectionOptions.shortcutItem in
//  scene(_:willConnectTo:options:).
//

import HotwireNative
import UIKit

public final class ShortcutsComponent: BridgeComponent {
    override public nonisolated class var name: String { "shortcuts" }

    /// The type bridgekit's shortcuts carry, to tell them from the app's own.
    public static let type = "dev.bridgekit.shortcut"

    /// Where a shortcut set by the page goes; nil for any other shortcut.
    public static func url(for item: UIApplicationShortcutItem) -> URL? {
        guard item.type == type, let string = item.userInfo?["url"] as? String else { return nil }
        return URL(string: string)
    }

    /// Writes the app's shortcuts; replaced in tests.
    var apply: @MainActor ([UIApplicationShortcutItem]) -> Void = { UIApplication.shared.shortcutItems = $0 }
    /// The shortcuts there are now; replaced in tests.
    var current: @MainActor () -> [UIApplicationShortcutItem] = { UIApplication.shared.shortcutItems ?? [] }

    override public func onReceive(message: Message) {
        switch message.event {
        case "set":
            guard let request: Shortcuts.Request = message.data() else { return }
            let items = Shortcuts.items(from: request.items)
            // Each page sets them; leave the system alone when nothing changed.
            guard !Shortcuts.same(items, current()) else { return }
            apply(items)
        default:
            logger.warning("Unknown shortcuts event: \(message.event)")
        }
    }
}

@MainActor
enum Shortcuts {
    struct Request: Decodable {
        let items: [Item]
    }

    struct Item: Decodable {
        let title: String
        let url: String
        var subtitle: String?
        var icon: String?
    }

    static func items(from items: [Item], bundle: Bundle? = nil) -> [UIApplicationShortcutItem] {
        items.prefix(4).compactMap { item in
            guard !item.title.isEmpty, URL(string: item.url) != nil else { return nil }
            return UIApplicationShortcutItem(type: ShortcutsComponent.type, localizedTitle: item.title,
                                             localizedSubtitle: item.subtitle, icon: icon(named: item.icon, in: bundle),
                                             userInfo: ["url": item.url as NSString])
        }
    }

    /// The icon rule: an image the app ships, else the SF Symbol.
    static func icon(named name: String?, in bundle: Bundle? = nil) -> UIApplicationShortcutIcon? {
        guard let name, !name.isEmpty else { return nil }
        if UIImage(named: name, in: bundle ?? Bridgekit.iconBundle, compatibleWith: nil) != nil {
            return UIApplicationShortcutIcon(templateImageName: name)
        }
        return UIImage(systemName: name) != nil ? UIApplicationShortcutIcon(systemImageName: name) : nil
    }

    static func same(_ left: [UIApplicationShortcutItem], _ right: [UIApplicationShortcutItem]) -> Bool {
        func key(_ item: UIApplicationShortcutItem) -> String {
            [item.type, item.localizedTitle, item.localizedSubtitle ?? "", item.userInfo?["url"] as? String ?? ""].joined(separator: "\u{1f}")
        }
        return left.map(key) == right.map(key)
    }
}
