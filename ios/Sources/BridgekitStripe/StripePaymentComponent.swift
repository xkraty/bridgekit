//
//  StripePaymentComponent.swift
//  BridgekitStripe
//
//  The native half of "stripe-payment": Stripe's PaymentSheet, presented
//  over the page with what the server answered. The web half is
//  bridgekit--stripe-payment (rendered by Bridgekit::StripePayment);
//  contract in docs/components/stripe-payment.md.
//
//  Web → native:
//    "pay"  { publishableKey, stripeAccount?, paymentIntent | setupIntent,
//             customer?: { id, ephemeralKey? , session? }, merchantName?,
//             returnUrl?, buttonLabel?, style?, delayedPaymentMethods?,
//             billing?, applePay?: { merchantId, countryCode }, appearance? }
//  Native → web, the reply:
//    { status: "completed" | "canceled" | "failed" | "unavailable", error? }
//
//  "completed" means the sheet confirmed the intent; the payment may still
//  be processing, so the server fulfils on Stripe's webhook, not on this.
//  Payment errors the person can fix (a declined card) stay in the sheet;
//  "failed" is a sheet that couldn't load.
//

import Bridgekit
import HotwireNative
import StripePaymentSheet
import UIKit

public final class StripePaymentComponent: BridgeComponent {
    override public nonisolated class var name: String { "stripe-payment" }

    /// The sheet on screen, kept alive while it is.
    private var sheet: PaymentSheet?

    override public func onReceive(message: Message) {
        switch message.event {
        case "pay":
            guard let request: StripePayment.Request = message.data() else {
                return answer(message, .init(status: "failed", error: "unreadable request"))
            }
            pay(request, for: message)
        default:
            logger.warning("Unknown stripe-payment event: \(message.event)")
        }
    }

    private func pay(_ request: StripePayment.Request, for message: Message) {
        guard sheet == nil else { return }
        guard let presenter = BridgekitStripe.presenter(for: delegate) else {
            return answer(message, .init(status: "unavailable", error: "no screen to present from"))
        }

        let configuration = StripePayment.configuration(for: request)
        let sheet: PaymentSheet
        if let secret = request.paymentIntent {
            sheet = PaymentSheet(paymentIntentClientSecret: secret, configuration: configuration)
        } else if let secret = request.setupIntent {
            sheet = PaymentSheet(setupIntentClientSecret: secret, configuration: configuration)
        } else {
            return answer(message, .init(status: "failed", error: "no client secret"))
        }

        self.sheet = sheet
        Task {
            let result = await sheet.present(from: presenter)
            self.sheet = nil
            answer(message, StripePayment.reply(for: result))
        }
    }

    private func answer(_ message: Message, _ result: StripePayment.Reply) {
        reply(with: message.replacing(data: result))
    }
}

/// The message and the sheet's configuration, apart from the component so
/// they can be tested alone.
@MainActor
enum StripePayment {
    struct Request: Decodable {
        struct Customer: Decodable {
            let id: String
            let ephemeralKey: String?
            let session: String?
        }

        struct ApplePay: Decodable {
            let merchantId: String
            let countryCode: String
        }

        struct Address: Decodable {
            let line1: String?
            let line2: String?
            let city: String?
            let state: String?
            let postalCode: String?
            let country: String?
        }

        struct Billing: Decodable {
            let name: String?
            let email: String?
            let phone: String?
            let address: Address?
        }

        let publishableKey: String
        let stripeAccount: String?
        let paymentIntent: String?
        let setupIntent: String?
        let customer: Customer?
        let merchantName: String?
        let returnUrl: String?
        let buttonLabel: String?
        let style: String?
        let delayedPaymentMethods: Bool?
        let billing: Billing?
        let applePay: ApplePay?
        let appearance: StripeAppearance?
    }

    struct Reply: Encodable, Equatable {
        var status: String
        var error: String?
    }

    static func configuration(for request: Request) -> PaymentSheet.Configuration {
        var configuration = PaymentSheet.Configuration()

        let client = STPAPIClient(publishableKey: request.publishableKey)
        client.stripeAccount = request.stripeAccount
        configuration.apiClient = client

        if let name = request.merchantName { configuration.merchantDisplayName = name }
        configuration.returnURL = request.returnUrl ?? BridgekitStripe.returnURL
        configuration.primaryButtonLabel = request.buttonLabel
        configuration.allowsDelayedPaymentMethods = request.delayedPaymentMethods ?? false
        configuration.style = switch request.style {
        case "light": .alwaysLight
        case "dark": .alwaysDark
        default: .automatic
        }

        if let customer = request.customer {
            if let session = customer.session {
                configuration.customer = .init(id: customer.id, customerSessionClientSecret: session)
            } else if let key = customer.ephemeralKey {
                configuration.customer = .init(id: customer.id, ephemeralKeySecret: key)
            }
        }
        if let applePay = request.applePay {
            configuration.applePay = .init(merchantId: applePay.merchantId, merchantCountryCode: applePay.countryCode)
        }
        if let billing = request.billing {
            configuration.defaultBillingDetails.name = billing.name
            configuration.defaultBillingDetails.email = billing.email
            configuration.defaultBillingDetails.phone = billing.phone
            if let address = billing.address {
                configuration.defaultBillingDetails.address = .init(
                    city: address.city, country: address.country, line1: address.line1,
                    line2: address.line2, postalCode: address.postalCode, state: address.state)
            }
        }
        if let appearance = request.appearance {
            configuration.appearance = paymentAppearance(appearance)
        }
        return configuration
    }

    static func paymentAppearance(_ request: StripeAppearance) -> PaymentSheet.Appearance {
        var appearance = PaymentSheet.Appearance()
        if let color = Bridgekit.color(named: request.primary) { appearance.colors.primary = color }
        if let color = Bridgekit.color(named: request.background) { appearance.colors.background = color }
        if let color = Bridgekit.color(named: request.text) {
            appearance.colors.text = color
            appearance.colors.componentText = color
        }
        if let color = Bridgekit.color(named: request.secondaryText) { appearance.colors.textSecondary = color }
        if let color = Bridgekit.color(named: request.danger) { appearance.colors.danger = color }
        if let color = Bridgekit.color(named: request.border) { appearance.colors.componentBorder = color }
        if let radius = request.cornerRadius { appearance.cornerRadius = CGFloat(radius) }
        return appearance
    }

    static func reply(for result: PaymentSheetResult) -> Reply {
        switch result {
        case .completed: Reply(status: "completed")
        case .canceled: Reply(status: "canceled")
        case .failed(let error): Reply(status: "failed", error: error.localizedDescription)
        }
    }
}

/// The appearance both components read: colours as "#RRGGBB" or the name of
/// a colour set the app ships, and a corner radius in points.
struct StripeAppearance: Decodable, Equatable {
    var primary: String?
    var background: String?
    var text: String?
    var secondaryText: String?
    var danger: String?
    var border: String?
    var cornerRadius: Double?
}
