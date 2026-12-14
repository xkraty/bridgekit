import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct ShortcutsAppUpdateTests {
    @Test func makesAtMostFourShortcutsThatCarryTheirURL() throws {
        let request = try #require(message("shortcuts", "set", """
            {"items":[{"title":"New booking","url":"https://app.test/bookings/new","icon":"plus"},
                      {"title":"A","url":"https://app.test/a"},{"title":"B","url":"https://app.test/b"},
                      {"title":"C","url":"https://app.test/c"},{"title":"D","url":"https://app.test/d"}]}
            """).data() as Shortcuts.Request?)
        let items = Shortcuts.items(from: request.items)

        #expect(items.map(\.localizedTitle) == ["New booking", "A", "B", "C"])
        #expect(ShortcutsComponent.url(for: items[0])?.absoluteString == "https://app.test/bookings/new")
        #expect(items[0].icon != nil)
    }

    @Test func otherShortcutsAreTheApps() {
        let own = UIApplicationShortcutItem(type: "app.compose", localizedTitle: "Compose", localizedSubtitle: nil,
                                            icon: nil, userInfo: ["url": "https://app.test" as NSString])
        #expect(ShortcutsComponent.url(for: own) == nil)
    }

    @Test func leavesTheSystemAloneWhenNothingChanged() {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = ShortcutsComponent(destination: screen, delegate: bridge)
        let store = Store()
        component.current = { store.items }
        component.apply = { store.items = $0; store.writes += 1 }

        let set = message("shortcuts", "set", #"{"items":[{"title":"Today","url":"https://app.test/today"}]}"#)
        component.didReceive(message: set)
        component.didReceive(message: set)

        #expect(store.writes == 1)
        #expect(store.items.map(\.localizedTitle) == ["Today"])
    }

    @Test func readsTheAppsVersion() {
        #expect(AppVersion.status(info: ["CFBundleShortVersionString": "1.4.0", "CFBundleVersion": "57"])
                == AppVersion.Status(platform: "ios", version: "1.4.0", build: "57"))
    }

    @Test func opensTheAppStorePage() {
        #expect(AppVersion.storeURL(appStoreID: "6450000000")?.absoluteString == "itms-apps://apps.apple.com/app/id6450000000")
        #expect(AppVersion.storeURL(appStoreID: "id6450000000")?.absoluteString == "itms-apps://apps.apple.com/app/id6450000000")
        #expect(AppVersion.storeURL(appStoreID: "com.example") == nil)
        #expect(AppVersion.storeURL(appStoreID: nil) == nil)
    }

    @Test func decodesTheAlert() throws {
        let json = #"{"title":"Update available","update":"Update","later":"Later","required":true,"appStoreId":"6450000000"}"#
        let alert = try JSONDecoder().decode(AppVersion.Alert.self, from: Data(json.utf8))
        #expect(alert.title == "Update available")
        #expect(alert.message == "")
        #expect(alert.required)
        #expect(alert.appStoreId == "6450000000")
    }

    @Test func laterHoldsTheAlertOffUnlessRequired() {
        defer { AppVersion.Asking.postponed = false; AppVersion.Asking.showing = false }
        AppVersion.Asking.postponed = false
        AppVersion.Asking.showing = false
        #expect(AppVersion.Asking.shouldAsk(required: false))

        AppVersion.Asking.postponed = true
        #expect(!AppVersion.Asking.shouldAsk(required: false))
        #expect(AppVersion.Asking.shouldAsk(required: true))

        AppVersion.Asking.showing = true
        #expect(!AppVersion.Asking.shouldAsk(required: true))
    }
}

@MainActor
private final class Store {
    var items: [UIApplicationShortcutItem] = []
    var writes = 0
}
