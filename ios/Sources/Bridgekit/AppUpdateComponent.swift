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
//
//  The version is CFBundleShortVersionString, the build CFBundleVersion.
//

import HotwireNative
import UIKit

public final class AppUpdateComponent: BridgeComponent {
    override public nonisolated class var name: String { "app-update" }

    /// Opens a URL; replaced in tests.
    var open: @MainActor (URL) -> Void = { UIApplication.shared.open($0) }

    override public func onReceive(message: Message) {
        switch message.event {
        case "status":
            reply(with: message.replacing(data: AppVersion.status()))
        case "update":
            let request: AppVersion.UpdateRequest = message.data() ?? AppVersion.UpdateRequest(appStoreId: nil)
            guard let url = AppVersion.storeURL(appStoreID: request.appStoreId) else {
                return logger.error("app-update: give the app's App Store id (app_store_id:) to open its page")
            }
            open(url)
        default:
            logger.warning("Unknown app-update event: \(message.event)")
        }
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
