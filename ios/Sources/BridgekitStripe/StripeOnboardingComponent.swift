//
//  StripeOnboardingComponent.swift
//  BridgekitStripe
//
//  The native half of "stripe-onboarding": Stripe Connect's account
//  onboarding (Connect embedded components, StripeConnect), full screen
//  over the page. The web half is bridgekit--stripe-onboarding (rendered by
//  Bridgekit::StripeOnboarding); contract in
//  docs/components/stripe-onboarding.md.
//
//  Web → native:
//    "present" { publishableKey, clientSecret, title?, fullTermsOfServiceUrl?,
//                recipientTermsOfServiceUrl?, privacyPolicyUrl?,
//                skipTermsOfServiceCollection?, collect?, futureRequirements?,
//                requirements?: { only } | { exclude }, appearance? }
//    "secret"  { clientSecret }  the answer to "needs-secret" (null: none)
//  Native → web, replies to "present":
//    { status: "needs-secret" }  Stripe asks for a fresh Account Session
//    { status: "exited" | "failed" | "unavailable", error? }
//
//  An Account Session's client secret is single-use, and Stripe asks for a
//  new one whenever the session runs out. The first comes with "present";
//  each later one is fetched by the page, with its own cookies, from the
//  same endpoint. The app holds no Stripe keys.
//
//  StripeConnect captures identity documents with the camera: the app's
//  Info.plist needs NSCameraUsageDescription (without it the component
//  answers "unavailable" rather than let Stripe's assertion stop the app).
//

import Bridgekit
import HotwireNative
@preconcurrency import StripeConnect
import UIKit

public final class StripeOnboardingComponent: BridgeComponent {
    override public nonisolated class var name: String { "stripe-onboarding" }

    /// The onboarding on screen, kept alive while it is.
    private var onboarding: StripeOnboarding.Session?

    override public func onReceive(message: Message) {
        switch message.event {
        case "present":
            guard let request: StripeOnboarding.Request = message.data() else {
                return answer(message, .init(status: "failed", error: "unreadable request"))
            }
            present(request, for: message)
        case "secret":
            let secret: StripeOnboarding.Secret? = message.data()
            onboarding?.supply(secret?.clientSecret)
        default:
            logger.warning("Unknown stripe-onboarding event: \(message.event)")
        }
    }

    private func present(_ request: StripeOnboarding.Request, for message: Message) {
        guard onboarding == nil else { return }
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            logger.error("stripe-onboarding: add NSCameraUsageDescription to Info.plist (Stripe scans identity documents)")
            return answer(message, .init(status: "unavailable", error: "NSCameraUsageDescription missing"))
        }
        guard let presenter = BridgekitStripe.presenter(for: delegate) else {
            return answer(message, .init(status: "unavailable", error: "no screen to present from"))
        }

        let session = StripeOnboarding.Session(
            request: request,
            askForSecret: { [weak self] in self?.answer(message, .init(status: "needs-secret")) },
            done: { [weak self] reply in
                self?.onboarding = nil
                self?.answer(message, reply)
            }
        )
        onboarding = session
        session.present(from: presenter)
    }

    private func answer(_ message: Message, _ result: StripeOnboarding.Reply) {
        reply(with: message.replacing(data: result))
    }
}

/// The messages and Stripe's objects, apart from the component so they can
/// be tested alone.
@MainActor
enum StripeOnboarding {
    struct Request: Decodable {
        struct Requirements: Decodable, Equatable {
            let only: [String]?
            let exclude: [String]?
        }

        let publishableKey: String
        let clientSecret: String
        let title: String?
        let fullTermsOfServiceUrl: String?
        let recipientTermsOfServiceUrl: String?
        let privacyPolicyUrl: String?
        let skipTermsOfServiceCollection: Bool?
        let collect: String?
        let futureRequirements: String?
        let requirements: Requirements?
        let appearance: StripeAppearance?
    }

    struct Secret: Decodable {
        let clientSecret: String?
    }

    struct Reply: Encodable, Equatable {
        var status: String
        var error: String?
    }

    /// How long a fresh session may take to come from the page before
    /// Stripe is told there is none.
    static let secretTimeout: TimeInterval = 30

    static func collectionOptions(for request: Request) -> AccountCollectionOptions {
        var options = AccountCollectionOptions()
        if request.collect == "eventually_due" { options.fields = .eventuallyDue }
        if request.futureRequirements == "include" { options.futureRequirements = .include }
        if let only = request.requirements?.only, !only.isEmpty {
            options.requirements = .only(only)
        } else if let exclude = request.requirements?.exclude, !exclude.isEmpty {
            options.requirements = .exclude(exclude)
        }
        return options
    }

    static func appearance(_ request: StripeAppearance?) -> EmbeddedComponentManager.Appearance {
        var appearance = EmbeddedComponentManager.Appearance()
        guard let request else { return appearance }
        appearance.colors.primary = Bridgekit.color(named: request.primary)
        appearance.colors.background = Bridgekit.color(named: request.background)
        appearance.colors.text = Bridgekit.color(named: request.text)
        appearance.colors.secondaryText = Bridgekit.color(named: request.secondaryText)
        appearance.colors.danger = Bridgekit.color(named: request.danger)
        appearance.colors.border = Bridgekit.color(named: request.border)
        if let radius = request.cornerRadius { appearance.cornerRadius.base = CGFloat(radius) }
        return appearance
    }

    /// Client secrets for Stripe: the first one given, then each from the
    /// page on request. Waiters share one request; a request unanswered
    /// within `secretTimeout` gets nil.
    @MainActor
    final class Secrets {
        private var first: String?
        private var waiting: [CheckedContinuation<String?, Never>] = []
        private var round = 0
        private let ask: () -> Void
        private let timeout: TimeInterval

        init(first: String, timeout: TimeInterval = StripeOnboarding.secretTimeout, ask: @escaping () -> Void) {
            self.first = first
            self.timeout = timeout
            self.ask = ask
        }

        func next() async -> String? {
            if let first {
                self.first = nil
                return first
            }
            return await withCheckedContinuation { continuation in
                waiting.append(continuation)
                guard waiting.count == 1 else { return }
                round += 1
                let round = round
                ask()
                Task { [timeout] in
                    try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    if self.round == round { self.supply(nil) }
                }
            }
        }

        func supply(_ secret: String?) {
            round += 1
            let waiters = waiting
            waiting = []
            waiters.forEach { $0.resume(returning: secret?.isEmpty == false ? secret : nil) }
        }
    }

    /// One onboarding: the manager, the controller and its delegate.
    @MainActor
    final class Session: @preconcurrency AccountOnboardingControllerDelegate {
        private let secrets: Secrets
        private let manager: EmbeddedComponentManager
        private let controller: AccountOnboardingController
        private let done: (Reply) -> Void
        private var loadError: String?
        private var finished = false

        init(request: Request, askForSecret: @escaping () -> Void, done: @escaping (Reply) -> Void) {
            let secrets = Secrets(first: request.clientSecret, ask: askForSecret)
            self.secrets = secrets
            self.done = done
            manager = EmbeddedComponentManager(
                apiClient: STPAPIClient(publishableKey: request.publishableKey),
                appearance: StripeOnboarding.appearance(request.appearance),
                fetchClientSecret: { @MainActor in await secrets.next() }
            )
            controller = manager.createAccountOnboardingController(
                fullTermsOfServiceUrl: request.fullTermsOfServiceUrl.flatMap(URL.init(string:)),
                recipientTermsOfServiceUrl: request.recipientTermsOfServiceUrl.flatMap(URL.init(string:)),
                privacyPolicyUrl: request.privacyPolicyUrl.flatMap(URL.init(string:)),
                skipTermsOfServiceCollection: request.skipTermsOfServiceCollection,
                collectionOptions: StripeOnboarding.collectionOptions(for: request)
            )
            controller.title = request.title
            controller.delegate = self
        }

        func present(from presenter: UIViewController) {
            controller.present(from: presenter)
        }

        func supply(_ secret: String?) {
            secrets.supply(secret)
        }

        func accountOnboardingDidExit(_ accountOnboarding: AccountOnboardingController) {
            finish(loadError.map { Reply(status: "failed", error: $0) } ?? Reply(status: "exited"))
        }

        func accountOnboarding(_ accountOnboarding: AccountOnboardingController, didFailLoadWithError error: Error) {
            // Stripe shows its own error and may call this more than once;
            // the page hears it when the person closes the screen.
            loadError = error.localizedDescription
        }

        private func finish(_ reply: Reply) {
            guard !finished else { return }
            finished = true
            secrets.supply(nil)
            done(reply)
        }
    }
}
