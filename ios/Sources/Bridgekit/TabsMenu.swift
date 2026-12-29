// A menu of tabs as Rails sends it ("tabs", docs/components/tabs.md), and
// what going from one to another takes. Mirrored on Android in TabsMenu.kt.

import Foundation

struct TabsMenu: Codable, Equatable {
    struct Tab: Codable, Equatable {
        let title: String
        let url: URL
        var iosIcon: String?
    }

    enum Change {
        /// The same menu.
        case none
        /// The same tabs under other titles or icons: they keep their pages.
        case relabel
        /// Another menu: every tab starts afresh.
        case swap
    }

    static let limit = 5
    static let none = TabsMenu(name: "none", tabs: [])

    let name: String
    let tabs: [Tab]

    var isEmpty: Bool { tabs.isEmpty }

    func change(to next: TabsMenu) -> Change {
        // No tabs is one state, whatever it is called.
        if isEmpty && next.isEmpty || self == next { return .none }
        return name == next.name && tabs.map(\.url) == next.tabs.map(\.url) ? .relabel : .swap
    }

    /// The tab `page` belongs to: the one it is the first page of (`exact`),
    /// else the one with the longest path above it, else the first.
    func start(for page: URL) -> (index: Int, exact: Bool) {
        let path = Self.path(page)
        if let index = tabs.firstIndex(where: { Self.path($0.url) == path }) { return (index, true) }

        let above = tabs.indices
            .filter { path.hasPrefix(Self.path(tabs[$0].url) + "/") }
            .max { Self.path(tabs[$0].url).count < Self.path(tabs[$1].url).count }
        return (above ?? 0, false)
    }

    /// Whether two addresses are one page, whatever their query.
    static func same(_ one: URL, _ other: URL) -> Bool { path(one) == path(other) }

    /// Without the trailing slash, so the root is "".
    private static func path(_ url: URL) -> String {
        url.path.hasSuffix("/") ? String(url.path.dropLast()) : url.path
    }
}

/// tabs' "set".
struct TabsRequest: Decodable {
    let name: String
    let url: URL
    let tabs: [TabsMenu.Tab]

    /// The menu, or nil when a tab is on another site than the page (its
    /// pages would open outside the app) or there are too many.
    var menu: TabsMenu? {
        guard tabs.count <= TabsMenu.limit,
              tabs.allSatisfy({ $0.url.scheme == url.scheme && $0.url.host == url.host && $0.url.port == url.port }) else { return nil }
        return TabsMenu(name: name, tabs: tabs)
    }
}
