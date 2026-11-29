//
//  ReviewComponent.swift
//  Bridgekit
//
//  The native half of "review": asks for the App Store rating prompt. The
//  web half is bridgekit--review (rendered by Bridgekit::Review); contract
//  in docs/components/review.md.
//
//  Web → native:
//    "request"  {}
//  No reply: StoreKit doesn't say whether it showed the prompt.
//
//  AppStore.requestReview(in:) on iOS 16+, SKStoreReviewController before.
//  Asks at most once per app launch, however many pages ask; Apple then
//  shows the prompt at most three times a year, and never in TestFlight.
//

import HotwireNative
import StoreKit
import UIKit

public final class ReviewComponent: BridgeComponent {
    override public nonisolated class var name: String { "review" }

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: HotwireNative.Message) {
        switch message.event {
        case "request":
            Review.request(in: viewController?.viewIfLoaded?.window?.windowScene)
        default:
            logger.warning("Unknown review event: \(message.event)")
        }
    }
}

@MainActor
enum Review {
    /// Whether this launch asked already.
    static var requested = false

    /// What asks StoreKit; replaced in tests.
    static var ask: (UIWindowScene) -> Void = { scene in
        if #available(iOS 16.0, *) {
            AppStore.requestReview(in: scene)
        } else {
            SKStoreReviewController.requestReview(in: scene)
        }
    }

    /// Asks once per launch. Without a scene (the screen is off screen) it
    /// doesn't count as asked.
    static func request(in scene: UIWindowScene?) {
        request(in: scene, ask: ask)
    }

    static func request<Scene>(in scene: Scene?, ask: (Scene) -> Void) {
        guard !requested, let scene else { return }
        requested = true
        ask(scene)
    }
}
