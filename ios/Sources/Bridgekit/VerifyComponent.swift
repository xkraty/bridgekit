//
//  VerifyComponent.swift
//  Bridgekit
//
//  The native half of "verify": Face ID, Touch ID or the passcode before
//  one action of the page goes ahead. The web half is bridgekit--verify
//  (put on an element by Bridgekit::Verify.data); contract in
//  docs/components/verify.md.
//
//  Web → native:
//    "verify"  { reason }
//  Native → web, the reply:
//    { status: "verified" | "cancelled" | "failed" | "unavailable" }
//
//  LocalAuthentication's deviceOwnerAuthentication: biometrics with the
//  passcode as the fallback. "unavailable" when the phone has no passcode,
//  or Face ID without the app's NSFaceIDUsageDescription (as with lock).
//

import HotwireNative
import LocalAuthentication
import UIKit

public final class VerifyComponent: BridgeComponent {
    override public nonisolated class var name: String { "verify" }

    /// Asks the system; replaced in tests.
    var evaluate: @MainActor (String) async -> String = { await Verify.system(reason: $0) }

    private var verifying = false

    override public func onReceive(message: Message) {
        switch message.event {
        case "verify":
            let request: Verify.Request = message.data() ?? Verify.Request(reason: nil)
            guard !verifying else { return }
            verifying = true
            Task {
                let status = await evaluate(Verify.reason(request.reason))
                verifying = false
                _ = try? await reply(with: message.replacing(data: Verify.Reply(status: status)))
            }
        default:
            logger.warning("Unknown verify event: \(message.event)")
        }
    }
}

@MainActor
enum Verify {
    struct Request: Decodable {
        let reason: String?
    }

    struct Reply: Encodable, Equatable {
        let status: String
    }

    /// The page's reason, or a plain one: iOS refuses an empty reason.
    static func reason(_ reason: String?) -> String {
        let trimmed = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? String(localized: "verify.reason", defaultValue: "Confirm it's you", bundle: Strings.bundle) : trimmed
    }

    nonisolated static func system(reason: String) async -> String {
        guard AppLock.systemCapability().available else { return "unavailable" }
        do {
            return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? "verified" : "failed"
        } catch {
            return status(for: error)
        }
    }

    nonisolated static func status(for error: Error) -> String {
        switch (error as? LAError)?.code {
        case .userCancel, .appCancel, .systemCancel, .userFallback: "cancelled"
        case .passcodeNotSet, .biometryNotAvailable, .notInteractive: "unavailable"
        default: "failed"
        }
    }
}
