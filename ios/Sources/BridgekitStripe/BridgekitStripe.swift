//
//  BridgekitStripe.swift
//  BridgekitStripe
//
//  bridgekit's Stripe components, in a product of their own so that only
//  apps that take payments link Stripe's SDK. Registered next to the rest:
//
//      Hotwire.registerBridgeComponents(Bridgekit.components + BridgekitStripe.components)
//
//  Both are server-driven: the page's endpoint answers with the client
//  secrets and every option (docs/components/stripe-payment.md,
//  docs/components/stripe-onboarding.md), so the app holds no Stripe keys
//  and needs no release to change them.
//

import Bridgekit
import HotwireNative
import OSLog
import StripePaymentSheet
import UIKit

@MainActor
public enum BridgekitStripe {
    /// The Stripe components: "stripe-payment" and "stripe-onboarding".
    public static let components: [BridgeComponent.Type] = [
        StripePaymentComponent.self,
        StripeOnboardingComponent.self
    ]

    /// Where Stripe sends the person back to the app after a payment method
    /// that leaves it (a bank's 3D Secure page, iDEAL, Klarna…): a URL with
    /// the app's own scheme ("agendyo://stripe-redirect"), registered under
    /// URL Types. Used when the server's answer gives no `returnUrl`.
    public static var returnURL: String?

    /// Hands a URL the app was opened with to Stripe. Call it first from the
    /// scene delegate's `scene(_:openURLContexts:)`; true when it was Stripe's.
    @discardableResult
    public static func handle(_ url: URL) -> Bool {
        StripeAPI.handleURLCallback(with: url)
    }

    /// The topmost screen above a component's destination, to present from.
    static func presenter(for delegate: BridgingDelegate?) -> UIViewController? {
        guard var top = delegate?.destination as? UIViewController else { return nil }
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

let logger = Logger(subsystem: "dev.bridgekit", category: "BridgekitStripe")
