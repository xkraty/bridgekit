import AuthenticationServices
import HotwireNative
import Testing
@testable import Bridgekit

@MainActor
struct StripeLinkTests {
    @Test func decodesTheOpenMessage() throws {
        let request = try #require(message("stripe-link", "open", #"{"url":"https://connect.stripe.com/setup/e/x","callbackScheme":"myapp"}"#).data() as StripeLink.Request?)
        #expect(request.url == "https://connect.stripe.com/setup/e/x")
        #expect(request.callbackScheme == "myapp")
    }

    @Test func opensOnlyWebPages() {
        #expect(StripeLink.url("https://connect.stripe.com/setup/e/x") != nil)
        #expect(StripeLink.url("javascript:alert(1)") == nil)
        #expect(StripeLink.url("myapp://stripe-link") == nil)
    }

    @Test func readsTheCallbackScheme() {
        #expect(StripeLink.scheme("myapp") == "myapp")
        #expect(StripeLink.scheme("my-app://stripe-link") == "my-app")
        #expect(StripeLink.scheme("https") == nil)
        #expect(StripeLink.scheme("") == nil)
        #expect(StripeLink.scheme("1app") == nil)
        #expect(StripeLink.scheme(nil) == nil)
    }

    @Test func repliesWithHowTheSheetEnded() {
        #expect(StripeLink.reply(callback: URL(string: "myapp://stripe-link"), error: nil) == .init(status: "returned"))
        #expect(StripeLink.reply(callback: nil, error: ASWebAuthenticationSessionError(.canceledLogin)) == .init(status: "closed"))
        #expect(StripeLink.reply(callback: nil, error: nil).status == "failed")
    }
}
