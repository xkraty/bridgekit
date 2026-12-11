//
//  Events.swift
//  Bridgekit
//
//  A small channel between the app's own native code and bridgekit's
//  components, outside any page: the app delegate hands the push token to
//  "push", and the app hears when the lock is turned on. Contract:
//  docs/events.md.
//
//      Bridgekit.post(.deviceToken, deviceToken)              // app → bridgekit
//      let watching = Bridgekit.observe(.lockEnabled) { on in  // bridgekit → app
//          analytics.track("lock", on)
//      }
//
//  Each event carries one type of value, checked by the compiler. The last
//  value of each event is kept, so an observer that asks for it
//  (`replay: true`) gets a value posted before it started listening.
//  Everything runs on the main actor.
//

import Foundation
import UIKit

/// A named event and the type of value it carries.
public struct BridgekitEvent<Value>: Hashable, Sendable {
    public let name: String

    public init(_ name: String) {
        self.name = name
    }
}

public extension BridgekitEvent where Value == Data {
    /// App → bridgekit: APNs' device token, from
    /// `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`.
    static var deviceToken: BridgekitEvent<Data> { .init("push.deviceToken") }
}

public extension BridgekitEvent where Value == Error {
    /// App → bridgekit: APNs refused, from
    /// `application(_:didFailToRegisterForRemoteNotificationsWithError:)`.
    static var deviceTokenFailed: BridgekitEvent<Error> { .init("push.deviceTokenFailed") }
}

public extension BridgekitEvent where Value == String {
    /// Bridgekit → app: the push token as the page gets it (hex), each time
    /// APNs hands one over.
    static var pushToken: BridgekitEvent<String> { .init("push.token") }
}

public extension BridgekitEvent where Value == URL {
    /// Push → app: a tapped notification's URL (Bridgekit.notificationOpened),
    /// for the scene to route: `navigator.route(url)`.
    static var notificationURL: BridgekitEvent<URL> { .init("push.notificationURL") }
}

public extension BridgekitEvent where Value == UIUserInterfaceStyle {
    /// Bridgekit → app: "theme" forced light or dark (or back to the system's).
    static var themeChanged: BridgekitEvent<UIUserInterfaceStyle> { .init("theme.changed") }
}

public extension BridgekitEvent where Value == Bool {
    /// Bridgekit → app: the lock was turned on (true) or off (false).
    static var lockEnabled: BridgekitEvent<Bool> { .init("lock.enabled") }
}

/// Stops an observer; keep it as long as the observer should run.
@MainActor
public final class BridgekitObservation {
    private var stop: (@MainActor () -> Void)?

    init(stop: @escaping @MainActor () -> Void) {
        self.stop = stop
    }

    public func cancel() {
        stop?()
        stop = nil
    }
}

/// The channel itself. One per app: `Bridgekit.events`.
@MainActor
public final class BridgekitEvents {
    private var observers: [String: [UUID: (Any) -> Void]] = [:]
    private var last: [String: Any] = [:]
    private var pending: Set<String> = []

    init() {}

    /// Hands `value` to every observer of `event`, and keeps it as the
    /// event's last value.
    /// `once`: the value is for one delivery, not kept as the last: with an
    /// observer it goes to it and is forgotten; without one it waits for the
    /// first `observe(_:replay: true)`, which takes it. A tapped
    /// notification's URL is posted this way, so a recreated scene doesn't
    /// open it again.
    public func post<Value>(_ event: BridgekitEvent<Value>, _ value: Value, once: Bool = false) {
        let handlers = observers[event.name].map { Array($0.values) } ?? []
        if once && !handlers.isEmpty {
            last[event.name] = nil
            pending.remove(event.name)
        } else {
            last[event.name] = value
            if once { pending.insert(event.name) } else { pending.remove(event.name) }
        }
        handlers.forEach { $0(value) }
    }

    /// Runs `handler` with each value posted to `event` from now on; with
    /// `replay`, first with the last one posted, if any.
    @discardableResult
    public func observe<Value>(_ event: BridgekitEvent<Value>, replay: Bool = false,
                               _ handler: @escaping @MainActor (Value) -> Void) -> BridgekitObservation {
        let id = UUID()
        observers[event.name, default: [:]][id] = { value in
            if let value = value as? Value { handler(value) }
        }
        if replay, let value = last[event.name] as? Value {
            if pending.remove(event.name) != nil { last[event.name] = nil }
            handler(value)
        }
        return BridgekitObservation { [weak self] in
            self?.observers[event.name]?[id] = nil
        }
    }

    /// The last value posted to `event`.
    public func last<Value>(_ event: BridgekitEvent<Value>) -> Value? {
        last[event.name] as? Value
    }
}

public extension Bridgekit {
    static let events = BridgekitEvents()

    /// `Bridgekit.events.post`.
    static func post<Value>(_ event: BridgekitEvent<Value>, _ value: Value, once: Bool = false) {
        events.post(event, value, once: once)
    }

    /// `Bridgekit.events.observe`.
    @discardableResult
    static func observe<Value>(_ event: BridgekitEvent<Value>, replay: Bool = false,
                               _ handler: @escaping @MainActor (Value) -> Void) -> BridgekitObservation {
        events.observe(event, replay: replay, handler)
    }
}
