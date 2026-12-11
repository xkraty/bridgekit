//
//  SignInComponent.swift
//  Bridgekit
//
//  The native half of "sign-in": Sign in with Apple or with Google, outside
//  the web view, handing the page the provider's id token for the server to
//  verify. The web half is bridgekit--sign-in (rendered by
//  Bridgekit::SignIn); contract in docs/components/sign-in.md.
//
//  Web → native:
//    "sign-in"  { provider: "apple" | "google", nonce? }
//  Native → web, the reply:
//    { status: "signed-in" | "cancelled" | "failed" | "unavailable",
//      provider?, idToken?, authorizationCode?, nonce?, email?, givenName?, familyName?, error? }
//
//  Apple: AuthenticationServices' ASAuthorizationController. The app needs
//  the "Sign in with Apple" capability. Apple sends the email and name only
//  the first time a person signs in to the app; the token always has the
//  stable user id ("sub") and, when shared, the email.
//
//  Google: Google's OAuth for iOS apps (authorization code with PKCE) in an
//  ASWebAuthenticationSession, so no Google SDK and no web-view sign-in
//  (which Google refuses). The app gives its iOS OAuth client id in
//  `SignInComponent.googleClientID` or Info.plist's GIDClientID; the
//  redirect is the reversed client id, which needs no URL type. The id
//  token's audience is that client id.
//
//  The nonce goes into both tokens as given, for the server to compare
//  with the one it kept.
//

import AuthenticationServices
import CryptoKit
import HotwireNative
import UIKit

public final class SignInComponent: BridgeComponent {
    override public nonisolated class var name: String { "sign-in" }

    /// The app's iOS OAuth client id for Google ("1234-abc.apps.googleusercontent.com").
    /// Nil: Info.plist's GIDClientID, the key Google's own SDK reads.
    @MainActor public static var googleClientID: String?

    /// The sign-in under way, kept alive while its sheet is up.
    private var session: AnyObject?

    private var window: UIWindow? {
        (delegate?.destination as? UIViewController)?.view.window
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "sign-in":
            guard let request: SignIn.Request = message.data() else { return }
            Task { await signIn(request, for: message) }
        default:
            logger.warning("Unknown sign-in event: \(message.event)")
        }
    }

    private func signIn(_ request: SignIn.Request, for message: Message) async {
        guard session == nil else { return }
        guard let window else { return answer(message, .init(status: "unavailable", error: "no window")) }

        let result: SignIn.Reply
        switch request.provider {
        case "apple":
            let apple = SignIn.Apple(window: window)
            session = apple
            result = await apple.signIn(nonce: request.nonce)
        case "google":
            guard let clientID = Self.googleClientID ?? Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
                  let google = SignIn.Google(clientID: clientID, window: window) else {
                logger.error("sign-in: set SignInComponent.googleClientID or GIDClientID in Info.plist")
                return answer(message, .init(status: "unavailable", provider: "google", error: "no Google client id"))
            }
            session = google
            result = await google.signIn(nonce: request.nonce)
        default:
            result = .init(status: "unavailable", error: "unknown provider")
        }
        session = nil
        answer(message, result)
    }

    private func answer(_ message: Message, _ answer: SignIn.Reply) {
        reply(with: message.replacing(data: answer))
    }
}

/// The providers' flows, apart from the component so they can be tested alone.
@MainActor
enum SignIn {
    struct Request: Decodable {
        let provider: String
        let nonce: String?
    }

    struct Reply: Encodable, Equatable {
        var status: String
        var provider: String?
        var idToken: String?
        var authorizationCode: String?
        var nonce: String?
        var email: String?
        var givenName: String?
        var familyName: String?
        var error: String?
    }

    /// Sign in with Apple.
    @MainActor
    final class Apple: NSObject, @preconcurrency ASAuthorizationControllerDelegate,
                       @preconcurrency ASAuthorizationControllerPresentationContextProviding {
        private let window: UIWindow
        private var continuation: CheckedContinuation<Reply, Never>?
        private var nonce: String?

        init(window: UIWindow) {
            self.window = window
        }

        func signIn(nonce: String?) async -> Reply {
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = nonce
            self.nonce = nonce
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            return await withCheckedContinuation { continuation in
                self.continuation = continuation
                controller.performRequests()
            }
        }

        private func finish(_ reply: Reply) {
            continuation?.resume(returning: reply)
            continuation = nil
        }

        func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
            window
        }

        func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                return finish(Reply(status: "failed", provider: "apple", error: "unexpected credential"))
            }
            finish(SignIn.reply(apple: credential.identityToken, code: credential.authorizationCode,
                                email: credential.email, name: credential.fullName, nonce: nonce))
        }

        func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
            finish(SignIn.reply(appleError: error))
        }
    }

    /// The reply for Apple's credential.
    static func reply(apple token: Data?, code: Data?, email: String?, name: PersonNameComponents?, nonce: String?) -> Reply {
        guard let token, let idToken = String(data: token, encoding: .utf8), !idToken.isEmpty else {
            return Reply(status: "failed", provider: "apple", error: "no identity token")
        }
        return Reply(status: "signed-in", provider: "apple", idToken: idToken,
                     authorizationCode: code.flatMap { String(data: $0, encoding: .utf8) },
                     nonce: nonce, email: email?.nonEmpty,
                     givenName: name?.givenName?.nonEmpty, familyName: name?.familyName?.nonEmpty)
    }

    static func reply(appleError error: Error) -> Reply {
        switch (error as? ASAuthorizationError)?.code {
        case .canceled: Reply(status: "cancelled", provider: "apple")
        // No Apple Account on the device, or the app lacks the capability.
        case .unknown, .notHandled: Reply(status: "unavailable", provider: "apple", error: error.localizedDescription)
        default: Reply(status: "failed", provider: "apple", error: error.localizedDescription)
        }
    }

    /// Google's OAuth for iOS apps: an authorization code with PKCE from the
    /// system's browser sheet, exchanged for tokens here.
    @MainActor
    final class Google: NSObject, @preconcurrency ASWebAuthenticationPresentationContextProviding {
        let clientID: String
        let redirectScheme: String
        private let window: UIWindow
        private var authentication: ASWebAuthenticationSession?

        /// Nil for a client id that isn't Google's iOS kind.
        init?(clientID: String, window: UIWindow) {
            guard let scheme = SignIn.redirectScheme(for: clientID) else { return nil }
            self.clientID = clientID
            self.redirectScheme = scheme
            self.window = window
        }

        var redirectURI: String { "\(redirectScheme):/oauth2redirect" }

        func signIn(nonce: String?) async -> Reply {
            let verifier = SignIn.codeVerifier()
            let state = UUID().uuidString
            let url = SignIn.authorizationURL(clientID: clientID, redirectURI: redirectURI, verifier: verifier, state: state, nonce: nonce)

            let (callback, error): (URL?, Error?) = await withCheckedContinuation { continuation in
                let session = ASWebAuthenticationSession(url: url, callbackURLScheme: redirectScheme) { url, error in
                    continuation.resume(returning: (url, error))
                }
                session.presentationContextProvider = self
                authentication = session
                if !session.start() { continuation.resume(returning: (nil, nil)) }
            }
            authentication = nil

            if let error {
                let cancelled = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
                return Reply(status: cancelled ? "cancelled" : "failed", provider: "google",
                             error: cancelled ? nil : error.localizedDescription)
            }
            guard let callback else { return Reply(status: "failed", provider: "google", error: "the sign-in sheet didn't open") }

            switch SignIn.code(from: callback, state: state) {
            case .failure(let message):
                return Reply(status: message == "access_denied" ? "cancelled" : "failed", provider: "google",
                             error: message == "access_denied" ? nil : message)
            case .success(let code):
                do {
                    let idToken = try await SignIn.exchange(code: code, clientID: clientID, redirectURI: redirectURI, verifier: verifier)
                    return Reply(status: "signed-in", provider: "google", idToken: idToken, nonce: nonce)
                } catch {
                    return Reply(status: "failed", provider: "google", error: error.localizedDescription)
                }
            }
        }

        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            window
        }
    }

    /// "com.googleusercontent.apps.1234-abc" for "1234-abc.apps.googleusercontent.com".
    nonisolated static func redirectScheme(for clientID: String) -> String? {
        let suffix = ".apps.googleusercontent.com"
        guard clientID.hasSuffix(suffix) else { return nil }
        let id = clientID.dropLast(suffix.count)
        return id.isEmpty ? nil : "com.googleusercontent.apps.\(id)"
    }

    /// PKCE's verifier: 64 random URL-safe characters.
    nonisolated static func codeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    nonisolated static func codeChallenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    nonisolated static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    nonisolated static func authorizationURL(clientID: String, redirectURI: String, verifier: String, state: String, nonce: String?) -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: codeChallenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "prompt", value: "select_account")
        ] + (nonce.map { [URLQueryItem(name: "nonce", value: $0)] } ?? [])
        return components.url!
    }

    enum CodeResult: Equatable {
        case success(String)
        case failure(String)
    }

    /// The code from Google's redirect, if its state is ours.
    nonisolated static func code(from callback: URL, state: String) -> CodeResult {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { return .failure(error) }
        guard value("state") == state else { return .failure("state mismatch") }
        guard let code = value("code"), !code.isEmpty else { return .failure("no code") }
        return .success(code)
    }

    struct TokenError: LocalizedError {
        let errorDescription: String?
    }

    /// Exchanges the code at Google's token endpoint. iOS clients have no
    /// secret: the PKCE verifier proves the code is ours.
    nonisolated static func exchange(code: String, clientID: String, redirectURI: String, verifier: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "grant_type", value: "authorization_code")
        ]
        request.httpBody = body.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: request)
        return try idToken(fromTokenResponse: data)
    }

    nonisolated static func idToken(fromTokenResponse data: Data) throws -> String {
        struct Response: Decodable {
            let id_token: String?
            let error: String?
            let error_description: String?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard let token = response.id_token, !token.isEmpty else {
            throw TokenError(errorDescription: response.error_description ?? response.error ?? "no id token")
        }
        return token
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
