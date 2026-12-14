//
//  AppUpdateComponent.swift
//  Bridgekit
//
//  The native half of "app-update": the app's version for the page, which
//  shows an "Update the app" banner when it is too old, and the way to the
//  App Store. The web half is bridgekit--app-update (rendered by
//  Bridgekit::AppUpdate); contract in docs/components/app-update.md.
//
//  Web → native:
//    "status"  {}             answered with { platform: "ios", version, build }
//    "update"  { appStoreId }  opens the app's page in the App Store
//    "alert"   { title, message, update, later, required, appStoreId }
//              a native alert, answered with
//              { action: "update" | "later" | "postponed" }
//
//  The version is CFBundleShortVersionString, the build CFBundleVersion.
//  The alert's Update opens the App Store; Later holds the alert off until
//  the app next launches ("postponed" answers the pages asking meanwhile).
//  A required alert has no Later and asks on every page.
//

import HotwireNative
import UIKit

public final class AppUpdateComponent: BridgeComponent {
    override public nonisolated class var name: String { "app-update" }

    /// Opens a URL; replaced in tests.
    var open: @MainActor (URL) -> Void = { UIApplication.shared.open($0) }

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "status":
            reply(with: message.replacing(data: AppVersion.status()))
        case "update":
            let request: AppVersion.UpdateRequest = message.data() ?? AppVersion.UpdateRequest(appStoreId: nil)
            update(appStoreID: request.appStoreId)
        case "alert":
            guard let alert: AppVersion.Alert = message.data() else { return }
            ask(alert, for: message)
        default:
            logger.warning("Unknown app-update event: \(message.event)")
        }
    }

    private func update(appStoreID: String?) {
        guard let url = AppVersion.storeURL(appStoreID: appStoreID) else {
            return logger.error("app-update: give the app's App Store id (app_store_id:) to open its page")
        }
        open(url)
    }

    private func ask(_ alert: AppVersion.Alert, for message: Message) {
        guard AppVersion.Asking.shouldAsk(required: alert.required), let presenter = viewController.map(Confirm.topmost) else {
            return answer(message, "postponed")
        }

        AppVersion.Asking.showing = true
        let controller = UIAlertController(title: alert.title, message: alert.message.isEmpty ? nil : alert.message,
                                           preferredStyle: .alert)
        let update = UIAlertAction(title: alert.update, style: .default) { [weak self] _ in
            AppVersion.Asking.showing = false
            self?.update(appStoreID: alert.appStoreId)
            self?.answer(message, "update")
        }
        if !alert.required {
            controller.addAction(UIAlertAction(title: alert.later, style: .cancel) { [weak self] _ in
                AppVersion.Asking.showing = false
                AppVersion.Asking.postponed = true
                self?.answer(message, "later")
            })
        }
        controller.addAction(update)
        controller.preferredAction = update
        presenter.present(controller, animated: true)
    }

    private func answer(_ message: Message, _ action: String) {
        reply(with: message.replacing(data: AppVersion.AlertReply(action: action)))
    }
}

enum AppVersion {
    struct Status: Encodable, Equatable {
        let platform: String
        let version: String
        let build: String
    }

    struct UpdateRequest: Decodable {
        let appStoreId: String?
    }

    struct Alert: Decodable {
        let title: String
        let message: String
        let update: String
        let later: String
        let required: Bool
        let appStoreId: String?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
            update = try container.decode(String.self, forKey: .update)
            later = try container.decodeIfPresent(String.self, forKey: .later) ?? ""
            required = try container.decodeIfPresent(Bool.self, forKey: .required) ?? false
            appStoreId = try container.decodeIfPresent(String.self, forKey: .appStoreId)
        }

        private enum CodingKeys: String, CodingKey { case title, message, update, later, required, appStoreId }
    }

    struct AlertReply: Encodable, Equatable {
        let action: String
    }

    /// Whether to ask now: never over an alert already up, and after Later
    /// not again until the app launches, unless the update is required.
    @MainActor
    enum Asking {
        static var showing = false
        static var postponed = false

        static func shouldAsk(required: Bool) -> Bool {
            !showing && (required || !postponed)
        }
    }

    static func status(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) -> Status {
        Status(platform: "ios", version: info["CFBundleShortVersionString"] as? String ?? "",
               build: info["CFBundleVersion"] as? String ?? "")
    }

    /// The App Store app's page for the app; nil without a numeric id.
    static func storeURL(appStoreID: String?) -> URL? {
        let id = (appStoreID ?? "").trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "id", with: "")
        guard !id.isEmpty, id.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "itms-apps://apps.apple.com/app/id\(id)")
    }
}
