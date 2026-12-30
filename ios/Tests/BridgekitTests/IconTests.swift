import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct IconTests {
    @Test func anAppShippedAssetWinsOverTheSFSymbolOfTheSameName() throws {
        let image = try #require(Bridgekit.icon(named: "person", in: .module))

        #expect(!image.isSymbolImage)
    }

    @Test func fallsBackToTheSFSymbol() throws {
        let image = try #require(Bridgekit.icon(named: "calendar", in: .module))

        #expect(image.isSymbolImage)
    }

    @Test func nothingForNoNameOrAnUnknownOne() {
        #expect(Bridgekit.icon(named: nil) == nil)
        #expect(Bridgekit.icon(named: "") == nil)
        #expect(Bridgekit.icon(named: "no-such-icon-anywhere") == nil)
    }

    @Test func registersEveryComponentUnderItsWebName() {
        #expect(Bridgekit.components.map { $0.name } == [
            "title-menu", "segments", "segments-bar", "confirm", "contact-picker", "contacts",
            "toast", "haptic", "menu", "nav-button", "fab", "tab-action", "review", "keyboard", "logo", "lock", "toolbar", "search",
            "share", "theme", "push", "permissions", "scan", "sign-in", "verify", "date-picker", "autocomplete", "add-contact", "save-contact",
            "document-scan", "location", "maps", "preview", "shortcuts", "app-update",
            "calendar-event", "subtitle", "tab-badge", "tabs", "overscroll", "section-index", "pager", "swipe-gesture", "stripe-link"
        ])
    }
}

struct PickerDecodingTests {
    @Test func missingFlagsDefaultToFalse() throws {
        let picker = try JSONDecoder().decode(Picker.self, from: Data(#"{"items":[{"title":"Everyone"}]}"#.utf8))

        #expect(picker.title == nil)
        #expect(picker.items == [Picker.Item(title: "Everyone")])
    }
}
