// Copied from joemasilotti/bridge-components (MIT, Copyright (c) 2025 Joseph Masilotti)
// at 444ca73. See THIRD_PARTY_NOTICES.md.

import HotwireNative
import StoreKit

public final class ReviewPromptComponent: BridgeComponent {
    override public nonisolated class var name: String { "review-prompt" }

    override public func onReceive(message: HotwireNative.Message) {
        guard let event = Event(rawValue: message.event) else { return }

        switch event {
        case .prompt:
            promptForReview()
        }
    }

    private func promptForReview() {
        if let scene = viewController?.view.window?.windowScene {
            if #available(iOS 16.0, *) {
                AppStore.requestReview(in: scene)
            } else {
                SKStoreReviewController.requestReview(in: scene)
            }
        }
    }
}

private extension ReviewPromptComponent {
    enum Event: String {
        case prompt
    }
}
