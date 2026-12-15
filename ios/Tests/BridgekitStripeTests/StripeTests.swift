import Foundation
import HotwireNative
import StripeConnect
import StripePaymentSheet
import Testing
@testable import BridgekitStripe

@MainActor
struct StripePaymentTests {
    @Test func readsTheSheetTheServerSent() throws {
        let request = try #require(message("stripe-payment", "pay", """
        {"publishableKey":"pk_test_1","stripeAccount":"acct_1","paymentIntent":"pi_1_secret_2","merchantName":"Agendyo",
         "returnUrl":"agendyo://stripe","buttonLabel":"Pay €12","style":"dark","delayedPaymentMethods":true,
         "customer":{"id":"cus_1","session":"cuss_secret"},"applePay":{"merchantId":"merchant.x","countryCode":"ES"},
         "billing":{"name":"Rita","address":{"country":"ES"}},"appearance":{"primary":"#4f46e5","cornerRadius":12}}
        """).data() as StripePayment.Request?)

        let configuration = StripePayment.configuration(for: request)
        #expect(configuration.apiClient.publishableKey == "pk_test_1")
        #expect(configuration.apiClient.stripeAccount == "acct_1")
        #expect(configuration.merchantDisplayName == "Agendyo")
        #expect(configuration.returnURL == "agendyo://stripe")
        #expect(configuration.primaryButtonLabel == "Pay €12")
        #expect(configuration.style == .alwaysDark)
        #expect(configuration.allowsDelayedPaymentMethods)
        #expect(configuration.customer?.id == "cus_1")
        #expect(configuration.applePay?.merchantId == "merchant.x")
        #expect(configuration.defaultBillingDetails.name == "Rita")
        #expect(configuration.defaultBillingDetails.address.country == "ES")
        #expect(configuration.appearance.cornerRadius == 12)
    }

    @Test func theAppsReturnURLWhenTheServerGivesNone() throws {
        BridgekitStripe.returnURL = "demo://stripe"
        defer { BridgekitStripe.returnURL = nil }
        let request = try #require(message("stripe-payment", "pay", #"{"publishableKey":"pk","setupIntent":"seti_secret"}"#)
            .data() as StripePayment.Request?)

        let configuration = StripePayment.configuration(for: request)
        #expect(configuration.returnURL == "demo://stripe")
        #expect(configuration.style == .automatic)
        #expect(configuration.customer == nil)
    }

    @Test func repliesWithTheSheetsOutcome() {
        struct Offline: LocalizedError { var errorDescription: String? { "offline" } }
        #expect(StripePayment.reply(for: .completed) == .init(status: "completed"))
        #expect(StripePayment.reply(for: .canceled) == .init(status: "canceled"))
        #expect(StripePayment.reply(for: .failed(error: Offline())) == .init(status: "failed", error: "offline"))
    }
}

@MainActor
struct StripeOnboardingTests {
    @Test func readsTheCollectionOptions() throws {
        let request = try #require(message("stripe-onboarding", "present", """
        {"publishableKey":"pk","clientSecret":"accs_1","title":"Payouts","collect":"eventually_due",
         "futureRequirements":"include","requirements":{"only":["external_account"]}}
        """).data() as StripeOnboarding.Request?)

        let options = StripeOnboarding.collectionOptions(for: request)
        #expect(request.title == "Payouts")
        #expect(options.fields == .eventuallyDue)
        #expect(options.futureRequirements == .include)
        #expect(options.requirements == .only(["external_account"]))

        let plain = try #require(message("stripe-onboarding", "present", #"{"publishableKey":"pk","clientSecret":"s"}"#)
            .data() as StripeOnboarding.Request?)
        #expect(StripeOnboarding.collectionOptions(for: plain) == AccountCollectionOptions())
    }

    @Test func theFirstSecretThenOnesFromThePage() async {
        var asked = 0
        let secrets = StripeOnboarding.Secrets(first: "accs_1") { asked += 1 }

        #expect(await secrets.next() == "accs_1")
        #expect(asked == 0)

        async let second = secrets.next()
        await Task.yield()
        #expect(asked == 1)
        secrets.supply("accs_2")
        #expect(await second == "accs_2")
    }

    @Test func noAnswerInTimeIsNoSecret() async {
        let secrets = StripeOnboarding.Secrets(first: "accs_1", timeout: 0.05) {}
        _ = await secrets.next()
        #expect(await secrets.next() == nil)
    }
}

func message(_ component: String, _ event: String, _ json: String) -> Message {
    Message(id: UUID().uuidString, component: component, event: event,
            metadata: .init(url: "https://example.test/pay"), jsonData: json)
}
