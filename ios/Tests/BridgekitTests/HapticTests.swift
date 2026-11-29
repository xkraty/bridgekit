import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct HapticTests {
    @Test func everyTypeMapsToAUIKitFeedback() {
        #expect(Haptic.Kind.success.feedback == .notification(.success))
        #expect(Haptic.Kind.warning.feedback == .notification(.warning))
        #expect(Haptic.Kind.error.feedback == .notification(.error))
        #expect(Haptic.Kind.selection.feedback == .selection)
        #expect(Haptic.Kind.light.feedback == .impact(.light))
        #expect(Haptic.Kind.medium.feedback == .impact(.medium))
        #expect(Haptic.Kind.heavy.feedback == .impact(.heavy))
    }

    @Test func theTypesAreTheWebHalfs() {
        #expect(Haptic.Kind.allCases.map(\.rawValue) == ["success", "warning", "error", "selection", "light", "medium", "heavy"])
    }

    @Test func playsAndIgnoresAnUnknownType() {
        let screen = FakeScreen()
        let component = HapticComponent(destination: screen, delegate: FakeBridge(destination: screen))

        component.didReceive(message: message("haptic", "play", #"{"type":"success"}"#))
        component.didReceive(message: message("haptic", "play", #"{"type":"rumble"}"#))
        component.didReceive(message: message("haptic", "play", "{}"))
    }
}
