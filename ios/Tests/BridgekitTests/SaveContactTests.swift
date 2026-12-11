import Contacts
import HotwireNative
import Testing
@testable import Bridgekit

@MainActor
struct SaveContactTests {
    @Test func savesUnseenOnlyWithFullAccess() {
        #expect(SavedContact.way(for: "authorized") == .silent)
        #expect(SavedContact.way(for: "limited") == .card)
        #expect(SavedContact.way(for: nil) == .none)
    }

    @Test func withoutAUsageDescriptionItIsDenied() async {
        #expect(await SavedContact.ask(info: [:]) == "denied")
    }

    /// Where the simulator never allowed contacts, as on CI: no prompt, an answer.
    @Test(.enabled(if: CNContactStore.authorizationStatus(for: .contacts) != .authorized))
    func savingNeverAsks() async throws {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = SaveContactComponent(destination: screen, delegate: bridge)
        component.didReceive(message: message("save-contact", "save", #"{"givenName":"Rita","phones":["600123456"]}"#))
        try await eventually { !bridge.replies.isEmpty }
        #expect(bridge.replies.first?.jsonData.contains("denied") == true)
    }
}
