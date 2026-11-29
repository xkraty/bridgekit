//
//  HapticComponent.swift
//  Bridgekit
//
//  The native half of "haptic": plays a haptic the page asks for. The web
//  half is bridgekit--haptic (rendered by Bridgekit::Haptic); contract in
//  docs/components/haptic.md.
//
//  Web → native:
//    "play"  { type: "success" | "warning" | "error" | "selection" | "light" | "medium" | "heavy" }
//  No reply.
//
//  success, warning and error are UINotificationFeedbackGenerator's,
//  selection is UISelectionFeedbackGenerator's, light/medium/heavy are
//  UIImpactFeedbackGenerator's styles. An unknown type is ignored. iOS
//  plays nothing when the person turned System Haptics off, and the
//  simulator never does.
//

import HotwireNative
import UIKit

public final class HapticComponent: BridgeComponent {
    override public nonisolated class var name: String { "haptic" }

    override public func onReceive(message: Message) {
        switch message.event {
        case "play":
            guard let request: Haptic.Request = message.data(), let kind = Haptic.Kind(rawValue: request.type) else { return }
            Haptic.play(kind)
        default:
            logger.warning("Unknown haptic event: \(message.event)")
        }
    }
}

@MainActor
enum Haptic {
    struct Request: Decodable {
        let type: String
    }

    enum Kind: String, CaseIterable {
        case success, warning, error, selection, light, medium, heavy

        /// How UIKit plays it.
        enum Feedback: Equatable {
            case notification(UINotificationFeedbackGenerator.FeedbackType)
            case selection
            case impact(UIImpactFeedbackGenerator.FeedbackStyle)
        }

        var feedback: Feedback {
            switch self {
            case .success: .notification(.success)
            case .warning: .notification(.warning)
            case .error: .notification(.error)
            case .selection: .selection
            case .light: .impact(.light)
            case .medium: .impact(.medium)
            case .heavy: .impact(.heavy)
            }
        }
    }

    static func play(_ kind: Kind) {
        switch kind.feedback {
        case .notification(let type): UINotificationFeedbackGenerator().notificationOccurred(type)
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        case .impact(let style): UIImpactFeedbackGenerator(style: style).impactOccurred()
        }
    }
}
