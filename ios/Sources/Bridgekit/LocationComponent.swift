//
//  LocationComponent.swift
//  Bridgekit
//
//  The native half of "location": the phone's current position, once,
//  for a form. The web half is bridgekit--location (rendered by
//  Bridgekit::Location); contract in docs/components/location.md.
//
//  Web → native:
//    "locate"  { precise }
//  Native → web, the reply:
//    { status: "located" | "denied" | "unavailable", latitude?, longitude?, accuracy? }
//
//  CLLocationManager.requestLocation, after asking for "while using the
//  app" permission the first time: the app's Info.plist needs
//  NSLocationWhenInUseUsageDescription. A person who allowed only an
//  approximate location gets one (accuracy in the kilometres).
//

import CoreLocation
import HotwireNative
import UIKit

public final class LocationComponent: BridgeComponent {
    override public nonisolated class var name: String { "location" }

    private var locator: Locator?

    override public func onReceive(message: Message) {
        switch message.event {
        case "locate":
            let request: Locator.Request = message.data() ?? Locator.Request(precise: true)
            guard locator == nil else { return }
            let locator = Locator()
            self.locator = locator
            Task {
                let reply = await locator.locate(precise: request.precise ?? true)
                self.locator = nil
                _ = try? await self.reply(with: message.replacing(data: reply))
            }
        default:
            logger.warning("Unknown location event: \(message.event)")
        }
    }
}

/// One position from Core Location, asking for permission first if needed.
@MainActor
final class Locator: NSObject, CLLocationManagerDelegate {
    struct Request: Decodable {
        var precise: Bool?
    }

    struct Reply: Encodable, Equatable {
        var status: String
        var latitude: Double?
        var longitude: Double?
        var accuracy: Double?
    }

    private let manager = CLLocationManager()
    private var authorized: CheckedContinuation<Void, Never>?
    private var located: CheckedContinuation<Reply, Never>?

    override init() {
        super.init()
        manager.delegate = self
    }

    func locate(precise: Bool) async -> Reply {
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { continuation in
                authorized = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        guard Locator.allowed(manager.authorizationStatus) else { return Reply(status: "denied") }

        manager.desiredAccuracy = precise ? kCLLocationAccuracyBest : kCLLocationAccuracyKilometer
        return await withCheckedContinuation { continuation in
            located = continuation
            manager.requestLocation()
        }
    }

    nonisolated static func allowed(_ status: CLAuthorizationStatus) -> Bool {
        status == .authorizedWhenInUse || status == .authorizedAlways
    }

    nonisolated static func reply(for location: CLLocation) -> Reply {
        Reply(status: "located", latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
              accuracy: location.horizontalAccuracy >= 0 ? location.horizontalAccuracy : nil)
    }

    nonisolated static func reply(for error: Error) -> Reply {
        Reply(status: (error as? CLError)?.code == .denied ? "denied" : "unavailable")
    }

    private func finish(_ reply: Reply) {
        located?.resume(returning: reply)
        located = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined else { return }
        Task { @MainActor in
            authorized?.resume()
            authorized = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let reply = Locator.reply(for: location)
        Task { @MainActor in finish(reply) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let reply = Locator.reply(for: error)
        Task { @MainActor in finish(reply) }
    }
}
