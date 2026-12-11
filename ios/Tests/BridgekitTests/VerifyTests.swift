import HotwireNative
import LocalAuthentication
import Testing
@testable import Bridgekit

@MainActor
struct VerifyTests {
    @Test func usesThePagesReasonOrAPlainOne() {
        #expect(Verify.reason(" Delete your account ") == "Delete your account")
        #expect(Verify.reason("  ") == "Confirm it's you")
        #expect(Verify.reason(nil) == "Confirm it's you")
    }

    @Test func readsLocalAuthenticationsErrors() {
        #expect(Verify.status(for: LAError(.userCancel)) == "cancelled")
        #expect(Verify.status(for: LAError(.userFallback)) == "cancelled")
        #expect(Verify.status(for: LAError(.passcodeNotSet)) == "unavailable")
        #expect(Verify.status(for: LAError(.authenticationFailed)) == "failed")
    }

    @Test func repliesWithTheStatus() async throws {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = VerifyComponent(destination: screen, delegate: bridge)
        let asked = Asked()
        component.evaluate = { asked.reasons.append($0); return "verified" }

        component.didReceive(message: message("verify", "verify", #"{"reason":"Show your card"}"#))
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(asked.reasons == ["Show your card"])
        #expect(bridge.replies.first?.jsonData == #"{"status":"verified"}"#)
    }
}

@MainActor
private final class Asked {
    var reasons: [String] = []
}
