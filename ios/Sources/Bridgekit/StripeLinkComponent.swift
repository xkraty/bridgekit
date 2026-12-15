//
//  StripeLinkComponent.swift
//  Bridgekit
//
//  The native half of "stripe-link": a Stripe-hosted page (an Account Link
//  for Connect onboarding) in the system's secure browser sheet, closing on
//  its own when Stripe sends the person back. No Stripe SDK. The web half is
//  bridgekit--stripe-link (rendered by Bridgekit::StripeOnboarding with
//  link: true); contract in docs/components/stripe-onboarding.md.
//
//  Web → native:
//    "open"  { url, callbackScheme }
//  Native → web, the reply:
//    { status: "returned" | "closed" | "failed" | "unavailable", error? }
//
//  An ASWebAuthenticationSession: the sheet closes when a page in it opens
//  callbackScheme://…, which is where the server's return page redirects.
//  "returned" then; "closed" when the person closed the sheet. Either way the
//  page reads the account's state from the server. The session is
//  ephemeral, so iOS asks no "wants to use stripe.com to sign in" question
//  and keeps no cookies. The scheme needs no URL type in Info.plist.
//

import AuthenticationServices
import HotwireNative
import UIKit

public final class StripeLinkComponent: BridgeComponent {
    override public nonisolated class var name: String { "stripe-link" }

    /// The sheet that's up, kept alive while it is.
    private var session: StripeLink.Session?

    private var window: UIWindow? {
        (delegate?.destination as? UIViewController)?.view.window
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "open":
            guard let request: StripeLink.Request = message.data() else { return }
            Task { await open(request, for: message) }
        default:
            logger.warning("Unknown stripe-link event: \(message.event)")
        }
    }

    private func open(_ request: StripeLink.Request, for message: Message) async {
        guard session == nil else { return }
        guard let url = StripeLink.url(request.url), let scheme = StripeLink.scheme(request.callbackScheme) else {
            return answer(message, .init(status: "failed", error: "give an https url and a callbackScheme"))
        }
        guard let window else { return answer(message, .init(status: "unavailable", error: "no window")) }

        let sheet = StripeLink.Session(window: window)
        session = sheet
        let result = await sheet.open(url, callbackScheme: scheme)
        session = nil
        answer(message, result)
    }

    private func answer(_ message: Message, _ answer: StripeLink.Reply) {
        reply(with: message.replacing(data: answer))
    }
}

@MainActor
enum StripeLink {
    struct Request: Decodable {
        let url: String
        let callbackScheme: String?
    }

    struct Reply: Encodable, Equatable {
        var status: String
        var error: String?
    }

    /// Only web pages: anything else isn't Stripe's hosted page.
    nonisolated static func url(_ string: String) -> URL? {
        guard let url = URL(string: string), ["https", "http"].contains(url.scheme?.lowercased()) else { return nil }
        return url
    }

    /// "myapp" from "myapp" or "myapp://…"; nil for one that isn't a scheme.
    nonisolated static func scheme(_ string: String?) -> String? {
        guard let string, let scheme = string.split(separator: ":").first.map(String.init), !scheme.isEmpty,
              scheme.first!.isLetter, scheme.allSatisfy({ $0.isLetter || $0.isNumber || "+-.".contains($0) }),
              !["http", "https"].contains(scheme.lowercased()) else { return nil }
        return scheme
    }

    /// How a session ended, as the page reads it.
    nonisolated static func reply(callback: URL?, error: Error?) -> Reply {
        if let error {
            if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin { return Reply(status: "closed") }
            return Reply(status: "failed", error: error.localizedDescription)
        }
        return callback == nil ? Reply(status: "failed", error: "the sheet didn't open") : Reply(status: "returned")
    }

    final class Session: NSObject, ASWebAuthenticationPresentationContextProviding {
        private let window: UIWindow
        private var authentication: ASWebAuthenticationSession?

        init(window: UIWindow) {
            self.window = window
        }

        func open(_ url: URL, callbackScheme: String) async -> Reply {
            let (callback, error): (URL?, Error?) = await withCheckedContinuation { continuation in
                let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { url, error in
                    continuation.resume(returning: (url, error))
                }
                session.presentationContextProvider = self
                session.prefersEphemeralWebBrowserSession = true
                authentication = session
                if !session.start() { continuation.resume(returning: (nil, nil)) }
            }
            authentication = nil
            return StripeLink.reply(callback: callback, error: error)
        }

        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            window
        }
    }
}
