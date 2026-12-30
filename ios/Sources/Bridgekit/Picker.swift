//
//  Picker.swift
//  Bridgekit
//
//  The message title-menu and segments share: the web sends a title and the
//  items, and the reply is the index of the one chosen. The web then clicks
//  that item's element, so navigation, its Turbo action and authorisation
//  all stay on the server.
//

import Foundation

/// The data of a "connect" message from bridgekit--title-menu or
/// bridgekit--segments.
struct Picker: Decodable, Equatable {
    /// The native control's label; nil to keep the screen's own title.
    let title: String?
    let items: [Item]
    /// Where title-menu draws its control: centred as the title (the
    /// default) or on the leading side of the bar. Segments ignores it.
    let placement: Placement

    enum Placement: String, Decodable {
        case center, leading
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        items = try container.decode([Item].self, forKey: .items)
        // An unknown placement (a newer web half) falls back to the default.
        placement = (try? container.decodeIfPresent(Placement.self, forKey: .placement)) ?? .center
    }

    private enum CodingKeys: String, CodingKey {
        case title, items, placement
    }

    struct Item: Decodable, Equatable {
        let title: String
        let iosIcon: String?
        let selected: Bool
        let destructive: Bool
        /// A quieter second line, in title-menu.
        let detail: String?

        init(title: String, iosIcon: String? = nil, selected: Bool = false, destructive: Bool = false, detail: String? = nil) {
            self.title = title
            self.iosIcon = iosIcon
            self.selected = selected
            self.destructive = destructive
            self.detail = detail
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            iosIcon = try container.decodeIfPresent(String.self, forKey: .iosIcon)
            selected = try container.decodeIfPresent(Bool.self, forKey: .selected) ?? false
            destructive = try container.decodeIfPresent(Bool.self, forKey: .destructive) ?? false
            detail = try container.decodeIfPresent(String.self, forKey: .detail)
        }

        private enum CodingKeys: String, CodingKey {
            case title, iosIcon, selected, destructive, detail
        }
    }
}

/// The reply to "connect": which item was chosen.
struct Selection: Encodable, Equatable {
    let index: Int
}
