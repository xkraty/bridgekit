//
//  PushComponent.swift
//  Bridgekit
//
//  The native half of "push": asks for permission to send push
//  notifications and hands the page this install's APNs token, which the
//  page POSTs to the server. The web half is bridgekit--push (rendered by
//  Bridgekit::Push); contract in docs/components/push.md.
//
//  Web → native, each answered with a reply:
//    "register"  {}  asks for permission if never asked, then registers
//    "status"    {}  never prompts; registers only if already allowed
//  and, without a reply:
//    "badge"     { count }  the app icon's badge; 0 clears it
//  Native → web, the reply:
//    { authorization: "granted" | "denied" | "undetermined", platform: "apple", device, token? }
//
//  The token reaches the app delegate, not a page, so the app forwards it
//  on bridgekit's event channel (Events.swift):
//
//      func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
//          Bridgekit.post(.deviceToken, deviceToken)
//      }
//      func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
//          Bridgekit.post(.deviceTokenFailed, error)
//      }
//
//  Each token is posted back as .pushToken, for app code that wants it too.
//
//  The token goes back through the page rather than straight to the
//  server: the page's fetch carries its session cookie and CSRF token, so
//  native code needs no endpoint, no cookie copying and no auth of its own.
//
//  iOS shows the permission prompt once per install; later "register"s get
//  the stored answer without a prompt. Every page view registers again,
//  which is cheap and is how a rotated token reaches the server.
//

import HotwireNative
import UIKit
import UserNotifications

public final class PushComponent: BridgeComponent {
    override public nonisolated class var name: String { "push" }

    override public func onReceive(message: Message) {
        switch message.event {
        case "register", "status":
            let asking = message.event == "register"
            Task {
                let reply = await Push.shared.register(asking: asking)
                _ = try? await self.reply(with: message.replacing(data: reply))
            }
        case "badge":
            guard let request: Push.Badge = message.data() else { return }
            Push.setBadge(request.count)
        default:
            logger.warning("Unknown push event: \(message.event)")
        }
    }
}

/// Push registration for the app: the permission, and the token APNs hands
/// the app delegate. One per app.
@MainActor
final class Push {
    static var shared = Push()

    enum Authorization: String, Encodable {
        case granted, denied, undetermined

        init(_ status: UNAuthorizationStatus) {
            switch status {
            case .authorized, .provisional, .ephemeral: self = .granted
            case .denied: self = .denied
            case .notDetermined: self = .undetermined
            @unknown default: self = .undetermined
            }
        }
    }

    /// The reply to every message.
    struct Reply: Encodable, Equatable {
        let authorization: Authorization
        var platform = "apple"
        let device: String
        let token: String?
    }

    // The outside world, replaced in tests.
    var authorization: @MainActor () async -> Authorization
    var requestAuthorization: @MainActor () async throws -> Bool
    var registerForRemoteNotifications: @MainActor () -> Void
    var deviceName: @MainActor () -> String
    /// How long a first registration waits for the app delegate, in seconds.
    var timeout: TimeInterval = 10

    init(authorization: @escaping @MainActor () async -> Authorization = {
             Authorization(await UNUserNotificationCenter.current().notificationSettings().authorizationStatus)
         },
         requestAuthorization: @escaping @MainActor () async throws -> Bool = {
             try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
         },
         registerForRemoteNotifications: @escaping @MainActor () -> Void = {
             UIApplication.shared.registerForRemoteNotifications()
         },
         deviceName: @escaping @MainActor () -> String = { UIDevice.current.name },
         events: BridgekitEvents = Bridgekit.events) {
        self.authorization = authorization
        self.requestAuthorization = requestAuthorization
        self.registerForRemoteNotifications = registerForRemoteNotifications
        self.deviceName = deviceName
        self.events = events
        // Replayed: a token the app delegate posted before the first page
        // asked counts.
        observations = [
            events.observe(.deviceToken, replay: true) { [weak self] in self?.didRegister(deviceToken: $0) },
            events.observe(.deviceTokenFailed) { [weak self] in self?.didFailToRegister($0) }
        ]
    }

    private let events: BridgekitEvents
    private var observations: [BridgekitObservation] = []

    /// The last token APNs gave this launch, as hex.
    private(set) var token: String?
    private var waiting: [UUID: CheckedContinuation<String?, Never>] = [:]
    private var warned = false

    // MARK: The app delegate's, through Bridgekit.post

    /// APNs gave the app a token (.deviceToken).
    func didRegister(deviceToken: Data) {
        let token = Self.hex(deviceToken)
        self.token = token
        finish(with: token)
        events.post(.pushToken, token)
    }

    /// APNs refused: a Simulator, no Push capability (.deviceTokenFailed).
    func didFailToRegister(_ error: Error) {
        logger.error("push: registration failed: \(error.localizedDescription)")
        finish(with: nil)
    }

    // MARK: The component's

    /// The permission, asked for first when `asking` and never asked; and
    /// with permission, the token.
    func register(asking: Bool) async -> Reply {
        var authorization = await authorization()
        if asking, authorization == .undetermined {
            do {
                authorization = try await requestAuthorization() ? .granted : .denied
            } catch {
                logger.error("push: asking for permission failed: \(error.localizedDescription)")
                authorization = await self.authorization()
            }
        }
        guard authorization == .granted else {
            return Reply(authorization: authorization, device: deviceName(), token: nil)
        }
        return Reply(authorization: .granted, device: deviceName(), token: await currentToken())
    }

    /// The token: the one this launch has already, with a registration
    /// behind it to pick up a rotation for the next page; else the one the
    /// registration brings, waiting at most `timeout`.
    func currentToken() async -> String? {
        if let token {
            registerForRemoteNotifications()
            return token
        }
        let id = UUID()
        let timeout = timeout
        return await withCheckedContinuation { continuation in
            waiting[id] = continuation
            registerForRemoteNotifications()
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(timeout, 0) * 1_000_000_000))
                self?.timedOut(id)
            }
        }
    }

    private func timedOut(_ id: UUID) {
        guard let continuation = waiting.removeValue(forKey: id) else { return }
        if !warned {
            warned = true
            logger.warning("push: no token yet; does the app delegate call Bridgekit.post(.deviceToken, deviceToken)?")
        }
        continuation.resume(returning: nil)
    }

    private func finish(with token: String?) {
        let waiting = waiting
        self.waiting = [:]
        waiting.values.forEach { $0.resume(returning: token) }
    }

    /// The token as the push services want it: two hex digits a byte.
    struct Badge: Decodable, Equatable {
        let count: Int
    }

    static var badgeSetter: @MainActor (Int) -> Void = { count in
        if #available(iOS 16.0, *) {
            UNUserNotificationCenter.current().setBadgeCount(count) { error in
                if let error { logger.error("push: setting the badge failed: \(error.localizedDescription)") }
            }
        } else {
            UIApplication.shared.applicationIconBadgeNumber = count
        }
    }

    static func setBadge(_ count: Int) {
        badgeSetter(max(count, 0))
    }

    /// The URL a notification carries under `key` in its payload (beside
    /// `aps`), absolute or relative to `base`. Nil when it has none.
    nonisolated static func url(in userInfo: [AnyHashable: Any], key: String = "url", base: URL? = nil) -> URL? {
        guard let string = (userInfo[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !string.isEmpty else { return nil }
        return URL(string: string, relativeTo: base)?.absoluteURL
    }

    static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}

public extension Bridgekit {
    /// Call from `userNotificationCenter(_:didReceive:withCompletionHandler:)`
    /// when the person taps a notification: posts the payload's URL (under
    /// `key`, "url" by default) as `.notificationURL`, for the scene to route.
    /// Relative URLs are resolved against `base`, the app's root URL. Returns
    /// whether the notification carried one.
    @discardableResult
    static func notificationOpened(_ response: UNNotificationResponse, key: String = "url", base: URL? = nil) -> Bool {
        guard let url = Push.url(in: response.notification.request.content.userInfo, key: key, base: base) else { return false }
        post(.notificationURL, url, once: true)
        return true
    }
}
