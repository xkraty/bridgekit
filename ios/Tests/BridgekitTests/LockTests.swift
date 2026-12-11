import Foundation
import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct LockTests {
    /// An AppLock with its own defaults, no scenes, and a scripted prompt.
    @MainActor
    final class Rig {
        var available = true
        var answers: [Bool] = []
        private(set) var asked: [String] = []
        var clock = Date(timeIntervalSince1970: 1_000_000)
        var protectedData = true
        let lock: AppLock

        init() {
            let defaults = UserDefaults(suiteName: "bridgekit-lock-\(UUID().uuidString)")!
            var rig: Rig?
            lock = AppLock(defaults: defaults,
                           capability: { rig!.available ? .init(available: true, kind: "faceID") : .unavailable },
                           authenticate: { reason in
                               rig!.asked.append(reason)
                               return rig!.answers.isEmpty ? false : rig!.answers.removeFirst()
                           },
                           scenes: { [] })
            rig = self
            lock.now = { rig!.clock }
            lock.protectedDataAvailable = { rig!.protectedData }
        }

        func turnOn(after: TimeInterval = 60) async {
            answers = [true]
            _ = await lock.enable(with: .init(title: "Unlock Example", button: "Try again", after: after))
            asked = []
        }
    }

    /// Lets the prompt's Task finish.
    func settle() async throws {
        try await Task.sleep(nanoseconds: 50_000_000)
    }

    // MARK: When a return locks

    @Test func locksAfterTheDelayOrWhenTheClockWentBack() {
        let since = Date(timeIntervalSince1970: 1000)

        #expect(!LockPolicy.shouldLock(enabled: true, since: since, now: since.addingTimeInterval(59), after: 60))
        #expect(LockPolicy.shouldLock(enabled: true, since: since, now: since.addingTimeInterval(60), after: 60))
        #expect(LockPolicy.shouldLock(enabled: true, since: since, now: since.addingTimeInterval(1), after: 0))
        #expect(LockPolicy.shouldLock(enabled: true, since: since, now: since.addingTimeInterval(-5), after: 60))
        #expect(!LockPolicy.shouldLock(enabled: false, since: since, now: since.addingTimeInterval(3600), after: 60))
    }

    @Test func aRequestTrimsItsStringsKeepsBlanksOutAndClampsTheDelay() {
        var settings = AppLock.Settings()

        settings.merge(.init(title: " Desbloquear ", button: "  ", after: 7200))
        #expect(settings == AppLock.Settings(enabled: false, title: "Desbloquear", button: "Unlock", after: 3600))

        settings.merge(.init(after: -3))
        #expect(settings.after == 0)
    }

    // MARK: Turning it on and off

    @Test func turningItOnAsksFirstAndACancelLeavesItOff() async {
        let rig = Rig()
        rig.answers = [false]

        #expect(await rig.lock.enable(with: .init(title: "Unlock Example")) == false)
        #expect(rig.asked == ["Unlock Example"])
        #expect(rig.lock.settings.enabled == false)

        rig.answers = [true]
        #expect(await rig.lock.enable(with: .init(title: "Unlock Example", button: "Try again", after: 120)) == true)
        #expect(rig.lock.settings == AppLock.Settings(enabled: true, title: "Unlock Example", button: "Try again", after: 120))
        #expect(rig.lock.status == AppLock.Status(available: true, kind: "faceID", enabled: true, after: 120))
    }

    @Test func aPhoneWithoutAPasscodeCantTurnItOn() async {
        let rig = Rig()
        rig.available = false

        #expect(await rig.lock.enable(with: .init()) == false)
        #expect(rig.asked.isEmpty)
        #expect(rig.lock.status.enabled == false)
    }

    @Test func thePageRefreshesTheStringsOnlyWhileItsOn() async {
        let rig = Rig()
        rig.lock.refresh(with: .init(title: "Desbloquear"))
        #expect(rig.lock.settings.title == "Unlock")

        await rig.turnOn()
        rig.lock.refresh(with: .init(title: "Desbloquear", after: 300))
        #expect(rig.lock.settings.title == "Desbloquear")
        #expect(rig.lock.settings.after == 300)
    }

    @Test func turningItOffUnlocks() async {
        let rig = Rig()
        await rig.turnOn()
        rig.lock.install()
        rig.lock.left()
        rig.clock += 3600
        rig.lock.returned()
        #expect(rig.lock.locked)

        rig.lock.disable()

        #expect(!rig.lock.locked)
        #expect(rig.lock.settings.enabled == false)
    }

    // MARK: Locking

    @Test func installingLocksOnlyWhenItsOn() async {
        let off = Rig()
        off.lock.install()
        #expect(!off.lock.locked)

        let on = Rig()
        await on.turnOn()
        on.lock.install()
        #expect(on.lock.locked)
    }

    @Test func aShortTripOutDoesntLockALongOneDoes() async {
        let rig = Rig()
        await rig.turnOn(after: 60)
        rig.lock.install()
        rig.lock.activated(nil)
        rig.answers = [true]
        try? await settle()
        #expect(!rig.lock.locked)

        rig.lock.left()
        rig.clock += 30
        rig.lock.returned()
        #expect(!rig.lock.locked)

        rig.lock.left()
        rig.clock += 61
        rig.lock.returned()
        #expect(rig.lock.locked)
    }

    @Test func itPromptsOnceAReturnAndAfterACancelWaitsForTheButton() async throws {
        let rig = Rig()
        await rig.turnOn()
        rig.lock.install()

        rig.answers = [false]
        rig.lock.activated(nil)
        try await settle()
        #expect(rig.asked == ["Unlock Example"])
        #expect(rig.lock.locked)

        rig.lock.activated(nil)
        try await settle()
        #expect(rig.asked.count == 1)

        rig.answers = [true]
        rig.lock.prompt()
        try await settle()
        #expect(rig.asked.count == 2)
        #expect(!rig.lock.locked)
    }

    @Test func aReturnAfterACancelPromptsAgainHoweverShortTheTrip() async throws {
        let rig = Rig()
        await rig.turnOn()
        rig.lock.install()
        rig.answers = [false]
        rig.lock.activated(nil)
        try await settle()
        #expect(rig.asked.count == 1)

        rig.lock.left()
        rig.clock += 2
        rig.lock.returned()
        rig.answers = [true]
        rig.lock.activated(nil)
        try await settle()

        #expect(rig.asked.count == 2)
        #expect(!rig.lock.locked)
    }

    @Test func aLaunchBeforeTheFirstUnlockDecidesWhenThePersonOpensTheApp() async {
        let rig = Rig()
        await rig.turnOn()
        rig.protectedData = false

        rig.lock.install()
        #expect(!rig.lock.locked)

        rig.protectedData = true
        rig.lock.returned()
        #expect(rig.lock.locked)
    }

    @Test func aPhoneThatLostItsPasscodeUnlocksAndTurnsItOff() async throws {
        let rig = Rig()
        await rig.turnOn()
        rig.lock.install()
        rig.available = false

        rig.lock.activated(nil)
        try await settle()

        #expect(rig.asked.isEmpty)
        #expect(!rig.lock.locked)
        #expect(rig.lock.settings.enabled == false)
    }

    @Test func theSystemPromptDoesntCountAsLeaving() async throws {
        let rig = Rig()
        await rig.turnOn(after: 0)
        rig.lock.install()

        // The prompt is up, and Face ID's sheet takes the app through the
        // background notifications: they don't count as a trip out.
        rig.answers = [true]
        rig.lock.activated(nil)
        #expect(rig.lock.authenticating)
        rig.lock.left()
        rig.clock += 5
        try await settle()
        rig.lock.returned()

        #expect(!rig.lock.locked)
    }

    @Test func faceIDKindsReadFromTheSystemsTypes() {
        #expect(AppLock.kind(of: .faceID, enrolled: true) == "faceID")
        #expect(AppLock.kind(of: .touchID, enrolled: true) == "touchID")
        #expect(AppLock.kind(of: .faceID, enrolled: false) == "passcode")
        #expect(AppLock.kind(of: .none, enrolled: true) == "passcode")
    }

    // MARK: The component

    @Test func theComponentRepliesWithTheStatusAfterEachMessage() async throws {
        let rig = Rig()
        let original = AppLock.shared
        AppLock.shared = rig.lock
        defer { AppLock.shared = original }
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = LockComponent(destination: screen, delegate: bridge)

        component.didReceive(message: message("lock", "connect", #"{"title":"Unlock Example"}"#))
        try await settle()
        #expect(bridge.replies.last?.event == "connect")
        #expect(bridge.replies.last?.jsonData.contains(#""enabled":false"#) == true)
        #expect(bridge.replies.last?.jsonData.contains(#""kind":"faceID""#) == true)

        rig.answers = [true]
        component.didReceive(message: message("lock", "enable", #"{"title":"Unlock Example","button":"Try again","after":120}"#))
        try await settle()
        #expect(bridge.replies.last?.event == "enable")
        #expect(bridge.replies.last?.jsonData.contains(#""enabled":true"#) == true)
        #expect(rig.lock.settings.button == "Try again")

        component.didReceive(message: message("lock", "disable"))
        try await settle()
        #expect(bridge.replies.last?.event == "disable")
        #expect(bridge.replies.last?.jsonData.contains(#""enabled":false"#) == true)
    }
}
