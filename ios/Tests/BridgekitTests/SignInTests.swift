import AuthenticationServices
import Foundation
import HotwireNative
import Testing
@testable import Bridgekit

@MainActor
struct SignInTests {
    @Test func decodesTheSignInMessage() throws {
        let request = try #require(message("sign-in", "sign-in", #"{"provider":"apple","nonce":"n-1"}"#).data() as SignIn.Request?)
        #expect(request.provider == "apple")
        #expect(request.nonce == "n-1")

        let bare = try #require(message("sign-in", "sign-in", #"{"provider":"google"}"#).data() as SignIn.Request?)
        #expect(bare.nonce == nil)
    }

    @Test func appleRepliesWithTheTokenAndFirstTimeDetails() {
        var name = PersonNameComponents()
        name.givenName = "Rita"
        name.familyName = " "
        let reply = SignIn.reply(apple: Data("eyJ.a.b".utf8), code: Data("c1".utf8), email: "rita@example.com", name: name, nonce: "n-1")

        #expect(reply == SignIn.Reply(status: "signed-in", provider: "apple", idToken: "eyJ.a.b", authorizationCode: "c1",
                                      nonce: "n-1", email: "rita@example.com", givenName: "Rita"))
    }

    @Test func appleWithoutATokenFailed() {
        #expect(SignIn.reply(apple: nil, code: nil, email: nil, name: nil, nonce: nil).status == "failed")
    }

    @Test func appleCancelIsCancelled() {
        #expect(SignIn.reply(appleError: ASAuthorizationError(.canceled)).status == "cancelled")
        #expect(SignIn.reply(appleError: ASAuthorizationError(.failed)).status == "failed")
    }

    @Test func googleRedirectsToTheReversedClientID() {
        #expect(SignIn.redirectScheme(for: "1234-abc.apps.googleusercontent.com") == "com.googleusercontent.apps.1234-abc")
        #expect(SignIn.redirectScheme(for: "1234-abc") == nil)
        #expect(SignIn.redirectScheme(for: ".apps.googleusercontent.com") == nil)
    }

    @Test func pkceMatchesRFC7636() {
        // RFC 7636, appendix B.
        #expect(SignIn.codeChallenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let verifier = SignIn.codeVerifier()
        #expect(verifier.count == 64)
        #expect(verifier.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
    }

    @Test func theAuthorizationURLAsksForAnIDToken() throws {
        let url = SignIn.authorizationURL(clientID: "1-a.apps.googleusercontent.com", redirectURI: "com.googleusercontent.apps.1-a:/oauth2redirect",
                                          verifier: "v", state: "s", nonce: "n-1")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })

        #expect(url.host == "accounts.google.com")
        #expect(query["scope"] == "openid email profile")
        #expect(query["code_challenge_method"] == "S256")
        #expect(query["nonce"] == "n-1")
        #expect(query["state"] == "s")
    }

    @Test func readsTheCodeOnlyWithOurState() {
        let ok = URL(string: "com.googleusercontent.apps.1-a:/oauth2redirect?state=s&code=4/abc")!
        #expect(SignIn.code(from: ok, state: "s") == .success("4/abc"))
        #expect(SignIn.code(from: ok, state: "other") == .failure("state mismatch"))
        let denied = URL(string: "com.googleusercontent.apps.1-a:/oauth2redirect?error=access_denied&state=s")!
        #expect(SignIn.code(from: denied, state: "s") == .failure("access_denied"))
    }

    @Test func readsTheIDTokenOrGoogleError() throws {
        #expect(try SignIn.idToken(fromTokenResponse: Data(#"{"id_token":"eyJ","access_token":"x"}"#.utf8)) == "eyJ")
        #expect(throws: SignIn.TokenError.self) {
            try SignIn.idToken(fromTokenResponse: Data(#"{"error":"invalid_grant","error_description":"Bad Request"}"#.utf8))
        }
    }
}
