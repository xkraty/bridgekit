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

    struct Item: Decodable, Equatable {
        let title: String
        let iosIcon: String?
        let selected: Bool
        let destructive: Bool

        init(title: String, iosIcon: String? = nil, selected: Bool = false, destructive: Bool = false) {
            self.title = title
            self.iosIcon = iosIcon
            self.selected = selected
            self.destructive = destructive
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            iosIcon = try container.decodeIfPresent(String.self, forKey: .iosIcon)
            selected = try container.decodeIfPresent(Bool.self, forKey: .selected) ?? false
            destructive = try container.decodeIfPresent(Bool.self, forKey: .destructive) ?? false
        }

        private enum CodingKeys: String, CodingKey {
            case title, iosIcon, selected, destructive
        }
    }
}

/// The reply to "connect": which item was chosen.
struct Selection: Encodable, Equatable {
    let index: Int
}
