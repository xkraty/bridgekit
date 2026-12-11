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

    @Test func theSameNumberHoweverItIsWritten() {
        #expect(SavedContact.sameNumber("+34600111222", "+34 600 11 12 22"))
        #expect(SavedContact.sameNumber("+34600111222", "600 11 12 22"))
        #expect(SavedContact.sameNumber("+34600111222", "0034 600-111-222"))
        #expect(SavedContact.sameNumber("+447700900123", "07700 900123"))
        #expect(SavedContact.sameNumber("112", "112"))
    }

    @Test func differentNumbers() {
        #expect(!SavedContact.sameNumber("+34600111222", "+34600111223"))
        #expect(!SavedContact.sameNumber("+34600111222", "+44600111222"))
        #expect(!SavedContact.sameNumber("+34600111222", "222"))
        #expect(!SavedContact.sameNumber("", ""))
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
