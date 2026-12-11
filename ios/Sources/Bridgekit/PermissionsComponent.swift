//
//  PermissionsComponent.swift
//  Bridgekit
//
//  The native half of "permissions": what the person allowed the app, for a
//  settings screen, and the way to the app's page in Settings. The web half
//  is bridgekit--permissions (rendered by Bridgekit::Permissions); contract
//  in docs/components/permissions.md.
//
//  Web → native:
//    "connect"     {}  answered now and each time the app is active again
//    "settings"    {}  opens the app's page in Settings
//    "disconnect"  {}  no more answers
//  Native → web, the reply to "connect":
//    { notifications, contacts, camera, location }, each
//    "granted" | "limited" | "denied" | "undetermined"
//
//  Reads only: no prompt, and no Info.plist key is needed to read a status.
//

import AVFoundation
import Contacts
import CoreLocation
import HotwireNative
import UIKit
import UserNotifications

public final class PermissionsComponent: BridgeComponent {
    override public nonisolated class var name: String { "permissions" }

    nonisolated(unsafe) private var observer: NSObjectProtocol?

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            watch()
            answer()
        case "settings":
            Permissions.openSettings()
        case "disconnect":
            stop()
        default:
            logger.warning("Unknown permissions event: \(message.event)")
        }
    }

    /// Answers again whenever the app comes back, from Settings or anywhere.
    private func watch() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.answer() }
        }
    }

    private func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func answer() {
        Task {
            let status = await Permissions.status()
            _ = try? await self.reply(to: "connect", with: status)
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }
}

/// The statuses, apart from the component so they can be tested alone.
@MainActor
enum Permissions {
    struct Status: Encodable, Equatable {
        let notifications: String
        let contacts: String
        let camera: String
        let location: String
    }

    static func status() async -> Status {
        let notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let manager = CLLocationManager()
        return Status(notifications: status(of: notifications),
                      contacts: status(of: CNContactStore.authorizationStatus(for: .contacts)),
                      camera: status(of: AVCaptureDevice.authorizationStatus(for: .video)),
                      location: status(of: manager.authorizationStatus, accuracy: manager.accuracyAuthorization))
    }

    static func status(of notifications: UNAuthorizationStatus) -> String {
        Push.Authorization(notifications).rawValue
    }

    static func status(of contacts: CNAuthorizationStatus) -> String {
        switch contacts {
        case .authorized: return "granted"
        case .denied, .restricted: return "denied"
        case .notDetermined: return "undetermined"
        default:
            if #available(iOS 18.0, *), contacts == .limited { return "limited" }
            return "undetermined"
        }
    }

    static func status(of camera: AVAuthorizationStatus) -> String {
        switch camera {
        case .authorized: return "granted"
        case .denied, .restricted: return "denied"
        case .notDetermined: return "undetermined"
        @unknown default: return "undetermined"
        }
    }

    static func status(of location: CLAuthorizationStatus, accuracy: CLAccuracyAuthorization) -> String {
        switch location {
        case .authorizedAlways, .authorizedWhenInUse: return accuracy == .reducedAccuracy ? "limited" : "granted"
        case .denied, .restricted: return "denied"
        case .notDetermined: return "undetermined"
        @unknown default: return "undetermined"
        }
    }

    /// The app's own page in Settings, where its permissions are.
    static func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
