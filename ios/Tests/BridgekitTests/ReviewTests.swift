import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct ReviewTests {
    @Test func asksOncePerLaunch() {
        var asked: [String] = []
        Review.requested = false

        Review.request(in: "scene") { asked.append($0) }
        Review.request(in: "scene") { asked.append($0) }

        #expect(asked == ["scene"])
    }

    @Test func withoutAWindowSceneItDoesntCountAsAsked() {
        var asked = 0
        Review.requested = false

        Review.request(in: nil as String?) { _ in asked += 1 }

        #expect(asked == 0)
        #expect(Review.requested == false)
    }

    @Test func aScreenOffScreenDoesntAsk() {
        var asked = 0
        Review.requested = false
        let original = Review.ask
        Review.ask = { _ in asked += 1 }
        defer { Review.ask = original }
        let screen = FakeScreen()
        let component = ReviewComponent(destination: screen, delegate: FakeBridge(destination: screen))

        component.didReceive(message: message("review", "request"))

        #expect(asked == 0)
        #expect(Review.requested == false)
    }
}
