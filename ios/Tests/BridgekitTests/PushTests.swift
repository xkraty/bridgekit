import Foundation
import Testing
import UserNotifications
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct PushTests {
    /// A Push whose permission starts as `authorization`, that answers the
    /// prompt with `allow`, and records prompts and registrations.
    @MainActor
    final class World {
        var authorization: Push.Authorization
        var allow: Bool
        var prompts = 0
        var registrations = 0
        var onRegister: (Push) -> Void = { _ in }
        let events = BridgekitEvents()

        init(_ authorization: Push.Authorization, allow: Bool = true) {
            self.authorization = authorization
            self.allow = allow
        }

        func push() -> Push {
            let push = Push(authorization: { self.authorization },
                            requestAuthorization: {
                                self.prompts += 1
                                self.authorization = self.allow ? .granted : .denied
                                return self.allow
                            },
                            registerForRemoteNotifications: {},
                            deviceName: { "Rita's iPhone" },
                            events: events)
            push.registerForRemoteNotifications = { [unowned push] in
                self.registrations += 1
                self.onRegister(push)
            }
            push.timeout = 0.05
            return push
        }
    }

    let bytes = Data([0x00, 0x0f, 0xa1, 0xff])

    @Test func theTokenIsTwoHexDigitsAByte() {
        #expect(Push.hex(bytes) == "000fa1ff")
    }

    @Test func theOSStatusesMapToThree() {
        #expect(Push.Authorization(.authorized) == .granted)
        #expect(Push.Authorization(.provisional) == .granted)
        #expect(Push.Authorization(.ephemeral) == .granted)
        #expect(Push.Authorization(.denied) == .denied)
        #expect(Push.Authorization(.notDetermined) == .undetermined)
    }

    @Test func registerAsksThenWaitsForTheAppDelegate() async {
        let world = World(.undetermined)
        world.onRegister = { push in
            Task { @MainActor in push.didRegister(deviceToken: bytes) }
        }
        let push = world.push()

        let reply = await push.register(asking: true)

        #expect(world.prompts == 1)
        #expect(reply == Push.Reply(authorization: .granted, device: "Rita's iPhone", token: "000fa1ff"))
        #expect(push.token == "000fa1ff")
    }

    @Test func statusNeverAsks() async {
        let world = World(.undetermined)
        let push = world.push()

        let reply = await push.register(asking: false)

        #expect(world.prompts == 0)
        #expect(world.registrations == 0)
        #expect(reply == Push.Reply(authorization: .undetermined, device: "Rita's iPhone", token: nil))
    }

    @Test func aNoIsAnswerWithoutAToken() async {
        let world = World(.undetermined, allow: false)
        let push = world.push()

        let reply = await push.register(asking: true)

        #expect(reply.authorization == .denied)
        #expect(reply.token == nil)
        #expect(world.registrations == 0)

        _ = await push.register(asking: true)
        #expect(world.prompts == 1)
    }

    @Test func withATokenAlreadyItAnswersAtOnceAndStillRegisters() async {
        let world = World(.granted)
        let push = world.push()
        push.didRegister(deviceToken: bytes)

        let reply = await push.register(asking: false)

        #expect(reply.token == "000fa1ff")
        #expect(world.registrations == 1)
    }

    @Test func aFailedRegistrationAnswersWithoutAToken() async {
        let world = World(.granted)
        world.onRegister = { push in
            Task { @MainActor in push.didFailToRegister(URLError(.notConnectedToInternet)) }
        }
        let push = world.push()

        let reply = await push.register(asking: false)

        #expect(reply == Push.Reply(authorization: .granted, device: "Rita's iPhone", token: nil))
    }

    @Test func withoutTheAppDelegateItGivesUpAfterTheTimeout() async {
        let world = World(.granted)
        let push = world.push()

        let reply = await push.register(asking: false)

        #expect(reply.token == nil)
        #expect(world.registrations == 1)
    }

    @Test func aRotatedTokenReplacesTheOldOne() async {
        let world = World(.granted)
        let push = world.push()
        push.didRegister(deviceToken: bytes)
        push.didRegister(deviceToken: Data([0xab]))

        #expect(await push.register(asking: false).token == "ab")
    }
}

@MainActor
@Suite(.serialized)
struct PushEventsTests {
    @Test func theAppDelegatePostsTheTokenAndTheAppHearsItBack() async {
        let events = BridgekitEvents()
        var heard: [String] = []
        events.observe(.pushToken) { heard.append($0) }
        let push = Push(authorization: { .granted }, requestAuthorization: { true },
                        registerForRemoteNotifications: { events.post(.deviceToken, Data([0xab, 0x01])) },
                        deviceName: { "iPhone" }, events: events)

        let reply = await push.register(asking: false)

        #expect(reply.token == "ab01")
        #expect(heard == ["ab01"])
    }

    @Test func aTokenPostedBeforePushStartedCounts() async {
        let events = BridgekitEvents()
        events.post(.deviceToken, Data([0x0f]))
        let push = Push(authorization: { .granted }, requestAuthorization: { true },
                        registerForRemoteNotifications: {}, deviceName: { "iPhone" }, events: events)

        #expect(push.token == "0f")
    }

    @Test func aNotificationsUrlIsReadFromItsPayload() {
        let base = URL(string: "https://example.test/")
        #expect(Push.url(in: ["url": "https://example.test/bookings/1", "aps": [:]]) == URL(string: "https://example.test/bookings/1"))
        #expect(Push.url(in: ["url": "/bookings/1"], base: base) == URL(string: "https://example.test/bookings/1"))
        #expect(Push.url(in: ["path": "/bookings/1"], key: "path", base: base) == URL(string: "https://example.test/bookings/1"))
        #expect(Push.url(in: ["url": " "]) == nil)
        #expect(Push.url(in: ["aps": [:]]) == nil)
    }

    @Test func badgeSetsTheCountNeverBelowZero() {
        var counts: [Int] = []
        let original = Push.badgeSetter
        Push.badgeSetter = { counts.append($0) }
        defer { Push.badgeSetter = original }

        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = PushComponent(destination: screen, delegate: bridge)
        defer { withExtendedLifetime(bridge) {} }
        component.didReceive(message: message("push", "badge", #"{"count":3}"#))
        component.didReceive(message: message("push", "badge", #"{"count":-2}"#))
        component.didReceive(message: message("push", "badge", #"{}"#))
        #expect(counts == [3, 0])
    }

    @Test func aOnceValueWaitsForOneReplayThenIsGone() {
        let events = BridgekitEvents()
        let url = URL(string: "https://example.test/b/1")!
        events.post(.notificationURL, url, once: true)
        var heard: [URL] = []

        let first = events.observe(.notificationURL, replay: true) { heard.append($0) }
        let second = events.observe(.notificationURL, replay: true) { heard.append($0) }
        defer { first.cancel(); second.cancel() }

        #expect(heard == [url])
        #expect(events.last(.notificationURL) == nil)

        events.post(.notificationURL, url, once: true)
        #expect(heard == [url, url, url])
        #expect(events.last(.notificationURL) == nil)
    }
}
