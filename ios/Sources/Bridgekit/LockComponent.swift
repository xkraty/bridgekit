//
//  LockComponent.swift
//  Bridgekit
//
//  The native half of "lock": locks the app behind Face ID, Touch ID, Optic
//  ID or the passcode, on launch and after a while in the background. The
//  web half is bridgekit--lock (rendered by Bridgekit::Lock); contract in
//  docs/components/lock.md.
//
//  Web → native, each answered with a reply:
//    "connect"  { title?, button?, after? }  while on, refreshes the stored strings
//    "enable"   { title, button, after }     asks for Face ID (or the passcode) first
//    "disable"  {}
//  Native → web, the reply to each:
//    { available, kind, enabled, after }
//
//  The component only flips the setting. AppLock does the locking, and
//  the app installs it once at launch, before a page shows:
//
//      AppLock.shared.install()   // application(_:didFinishLaunchingWithOptions:)
//
//  The setting lives in UserDefaults, per install: it is the phone's, not
//  the account's. The app turns it off on sign-out (AppLock.shared.disable(),
//  or Bridgekit::Lock.disable_data on the sign-out button).
//

import HotwireNative
import LocalAuthentication
import UIKit

public final class LockComponent: BridgeComponent {
    override public nonisolated class var name: String { "lock" }

    override public func onReceive(message: Message) {
        let lock = AppLock.shared
        let request: AppLock.Request = message.data() ?? AppLock.Request()
        switch message.event {
        case "connect":
            if !lock.installed {
                logger.warning("lock: AppLock.shared.install() wasn't called at launch, so a cold start isn't locked")
            }
            lock.install()
            lock.refresh(with: request)
            answer(message)
        case "enable":
            lock.install()
            Task {
                _ = await lock.enable(with: request)
                self.answer(message)
            }
        case "disable":
            lock.disable()
            answer(message)
        default:
            logger.warning("Unknown lock event: \(message.event)")
        }
    }

    private func answer(_ message: Message) {
        let status = AppLock.shared.status
        Task { _ = try? await self.reply(with: message.replacing(data: status)) }
    }
}

/// The lock itself: when to lock, the lock screen, and the system prompt.
/// One per app; the app installs it at launch.
@MainActor
public final class AppLock: NSObject {
    public internal(set) static var shared = AppLock()

    /// What "connect" and "enable" carry; anything missing keeps what's stored.
    struct Request: Decodable, Equatable {
        var title: String?
        var button: String?
        var after: TimeInterval?
    }

    /// What's stored on the phone.
    struct Settings: Codable, Equatable {
        var enabled = false
        var title = "Unlock"
        var button = "Unlock"
        var after: TimeInterval = 60

        mutating func merge(_ request: Request) {
            if let title = request.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty { self.title = title }
            if let button = request.button?.trimmingCharacters(in: .whitespacesAndNewlines), !button.isEmpty { self.button = button }
            if let after = request.after, after.isFinite { self.after = min(max(after.rounded(), 0), 3600) }
        }
    }

    /// Whether the phone can lock, and with what.
    struct Capability: Equatable {
        let available: Bool
        let kind: String

        static let unavailable = Capability(available: false, kind: "none")
    }

    /// The reply to every message.
    struct Status: Encodable, Equatable {
        let available: Bool
        let kind: String
        let enabled: Bool
        let after: Int
    }

    static let key = "dev.bridgekit.lock"

    // The outside world, replaced in tests.
    var defaults: UserDefaults
    var capability: @MainActor () -> Capability
    var authenticate: @MainActor (String) async -> Bool
    var scenes: @MainActor () -> [UIWindowScene]
    var now: @MainActor () -> Date = { Date() }
    var protectedDataAvailable: @MainActor () -> Bool = { UIApplication.shared.isProtectedDataAvailable }

    init(defaults: UserDefaults = .standard,
         capability: @escaping @MainActor () -> Capability = { AppLock.systemCapability() },
         authenticate: @escaping @MainActor (String) async -> Bool = { await AppLock.systemAuthenticate(reason: $0) },
         scenes: @escaping @MainActor () -> [UIWindowScene] = { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene } }) {
        self.defaults = defaults
        self.capability = capability
        self.authenticate = authenticate
        self.scenes = scenes
    }

    private(set) var installed = false
    private(set) var locked = false
    private(set) var authenticating = false
    /// The system prompt opens by itself once per return; after a cancel it
    /// waits for the lock screen's button.
    private var promptOnActive = false
    private var backgroundedAt: Date?
    /// Launched in the background before the phone's first unlock, when
    /// UserDefaults can't be read: the launch's lock waits for the person.
    private var launchPending = false
    /// The lock screens, one per scene, each with the window that was key.
    private var covers: [ObjectIdentifier: (window: UIWindow, previousKey: UIWindow?)] = [:]

    var settings: Settings {
        get { defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings() }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.key) }
    }

    var status: Status {
        let capability = capability()
        let settings = settings
        return Status(available: capability.available, kind: capability.kind,
                      enabled: capability.available && settings.enabled, after: Int(settings.after))
    }

    // MARK: The app's API

    /// Starts watching the app's scenes; locks now if the lock is on. Call
    /// once at launch, before a page shows. Calling it again does nothing.
    public func install() {
        guard !installed else { return }
        installed = true
        launchPending = true
        checkLaunch()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(sceneWillConnect), name: UIScene.willConnectNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneWillDeactivate), name: UIScene.willDeactivateNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneDidEnterBackground), name: UIScene.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneWillEnterForeground), name: UIScene.willEnterForegroundNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneDidActivate), name: UIScene.didActivateNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneDidDisconnect), name: UIScene.didDisconnectNotification, object: nil)

        if locked { scenes().forEach(cover) }
    }

    /// Turns the lock off and takes the lock screen away: for sign-out.
    public func disable() {
        var settings = settings
        let was = settings.enabled
        settings.enabled = false
        self.settings = settings
        unlock()
        if was { Bridgekit.post(.lockEnabled, false) }
    }

    // MARK: The component's

    /// While the lock is on, the page's strings and delay replace the stored
    /// ones (a new language, a new delay).
    func refresh(with request: Request) {
        guard settings.enabled else { return }
        var settings = settings
        settings.merge(request)
        self.settings = settings
    }

    /// Turns the lock on after the person proves they can unlock. False
    /// when they cancel, or the phone can't lock.
    func enable(with request: Request) async -> Bool {
        guard capability().available else { return false }
        guard !authenticating else { return settings.enabled }
        var next = settings
        next.merge(request)

        authenticating = true
        let unlocked = await authenticate(next.title)
        authenticating = false
        guard unlocked else { return false }

        next.enabled = true
        settings = next
        Bridgekit.post(.lockEnabled, true)
        return true
    }

    // MARK: Scenes

    @objc private func sceneWillConnect(_ notification: Notification) {
        if locked, let scene = notification.object as? UIWindowScene { cover(scene) }
    }

    /// Covers the screen as the app leaves the foreground, so the app
    /// switcher's snapshot shows the lock screen, not the page.
    @objc private func sceneWillDeactivate(_ notification: Notification) {
        guard settings.enabled, !authenticating, let scene = notification.object as? UIWindowScene else { return }
        cover(scene)
    }

    @objc private func sceneDidEnterBackground(_ notification: Notification) {
        left()
    }

    @objc private func sceneWillEnterForeground(_ notification: Notification) {
        returned()
    }

    @objc private func sceneDidActivate(_ notification: Notification) {
        activated(notification.object as? UIWindowScene)
    }

    @objc private func sceneDidDisconnect(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        covers.removeValue(forKey: ObjectIdentifier(scene))?.window.isHidden = true
    }

    /// Decides the launch's lock once the setting can be read.
    private func checkLaunch() {
        guard launchPending, protectedDataAvailable() else { return }
        launchPending = false
        if settings.enabled { lock() }
    }

    /// The app went to the background. Face ID's own sheet and the passcode
    /// screen don't count: only a real trip out does.
    func left() {
        guard settings.enabled, !authenticating, backgroundedAt == nil else { return }
        backgroundedAt = now()
    }

    /// The app is coming back: it locks if it was away long enough, and a
    /// lock left from before (a cancel) prompts again.
    func returned() {
        checkLaunch()
        defer { backgroundedAt = nil }
        guard !authenticating, let since = backgroundedAt else { return }
        let settings = settings
        if locked {
            promptOnActive = true
        } else if LockPolicy.shouldLock(enabled: settings.enabled, since: since, now: now(), after: settings.after) {
            lock()
        }
    }

    /// The app is active again: the lock screen and the prompt if locked,
    /// the page otherwise.
    func activated(_ scene: UIWindowScene?) {
        checkLaunch()
        guard !authenticating else { return }
        guard locked else {
            if let scene { uncover(scene) }
            return
        }
        if let scene { cover(scene) }
        if promptOnActive {
            promptOnActive = false
            prompt()
        }
    }

    // MARK: Locking

    private func lock() {
        locked = true
        promptOnActive = true
    }

    /// Asks for Face ID (or the passcode). A phone that no longer has a
    /// passcode can't be checked, so it unlocks and the setting turns off.
    func prompt() {
        guard locked, !authenticating else { return }
        guard capability().available else { return disable() }
        authenticating = true
        let title = settings.title
        Task {
            let unlocked = await authenticate(title)
            authenticating = false
            if unlocked { unlock() }
        }
    }

    private func unlock() {
        locked = false
        promptOnActive = false
        covers.values.forEach(Self.remove)
        covers = [:]
    }

    /// The lock screen, a window above the app's own (its sheets and alerts
    /// too). It takes the key window, so a hardware keyboard can't type into
    /// the page beneath. One per scene.
    private func cover(_ scene: UIWindowScene) {
        let id = ObjectIdentifier(scene)
        guard covers[id] == nil else { return }
        scene.windows.forEach { $0.endEditing(true) }
        let previousKey = scene.windows.first(where: \.isKeyWindow)

        let settings = settings
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = LockScreen(title: settings.title, button: settings.button) { [weak self] in
            self?.prompt()
        }
        window.makeKeyAndVisible()
        covers[id] = (window, previousKey)
    }

    private func uncover(_ scene: UIWindowScene) {
        covers.removeValue(forKey: ObjectIdentifier(scene)).map(Self.remove)
    }

    private static func remove(_ cover: (window: UIWindow, previousKey: UIWindow?)) {
        cover.window.isHidden = true
        cover.previousKey?.makeKey()
    }

    // MARK: The system

    /// What LocalAuthentication offers. Face ID without the app's
    /// NSFaceIDUsageDescription would be refused, so it counts as unavailable.
    nonisolated static func systemCapability(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) -> Capability {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .unavailable }
        let enrolled = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        if context.biometryType == .faceID, info["NSFaceIDUsageDescription"] == nil {
            logger.fault("lock: the app has no NSFaceIDUsageDescription in its Info.plist, so Face ID would be refused")
            return .unavailable
        }
        return Capability(available: true, kind: kind(of: context.biometryType, enrolled: enrolled))
    }

    nonisolated static func kind(of type: LABiometryType, enrolled: Bool) -> String {
        guard enrolled else { return "passcode" }
        switch type {
        case .faceID: return "faceID"
        case .touchID: return "touchID"
        default:
            if #available(iOS 17.0, *), type == .opticID { return "opticID" }
            return "passcode"
        }
    }

    /// Face ID, Touch ID or Optic ID, with the passcode as the fallback.
    nonisolated static func systemAuthenticate(reason: String) async -> Bool {
        let context = LAContext()
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            logger.info("lock: not unlocked: \(error.localizedDescription)")
            return false
        }
    }
}

/// When a return locks.
enum LockPolicy {
    /// Away for `after` seconds or more. A clock set back counts as long
    /// enough: better one prompt too many than an open app.
    static func shouldLock(enabled: Bool, since: Date, now: Date, after: TimeInterval) -> Bool {
        guard enabled else { return false }
        let away = now.timeIntervalSince(since)
        return away < 0 || away >= after
    }
}

/// The screen while locked: a lock symbol, the title, and a button to ask
/// again after a cancel.
final class LockScreen: UIViewController {
    private let titleText: String
    private let buttonText: String
    private let onUnlock: () -> Void

    init(title: String, button: String, onUnlock: @escaping () -> Void) {
        titleText = title
        buttonText = button
        self.onUnlock = onUnlock
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        // VoiceOver stays on the lock screen, not the page beneath.
        view.accessibilityViewIsModal = true

        let symbol = UIImageView(image: UIImage(systemName: "lock.fill",
                                                withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)))
        symbol.tintColor = .secondaryLabel
        symbol.accessibilityElementsHidden = true

        let label = UILabel()
        label.text = titleText
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.numberOfLines = 0

        var configuration = UIButton.Configuration.filled()
        configuration.title = buttonText
        configuration.buttonSize = .large
        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in self?.onUnlock() })

        let stack = UIStackView(arrangedSubviews: [symbol, label, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.layoutMarginsGuide.trailingAnchor),
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
    }
}
