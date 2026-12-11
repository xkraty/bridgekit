//
//  ThemeComponent.swift
//  Bridgekit
//
//  The native half of "theme": forces light or dark mode from the page. The
//  web half is bridgekit--theme; contract in docs/components/theme.md.
//  Based on the theme component of joemasilotti/bridge-components (MIT, see
//  THIRD_PARTY_NOTICES.md).
//
//  Web → native:
//    "connect"  { theme: "light" | "dark" | "" }  "" follows the system
//
//  Every window of the app takes the style; a change is posted as
//  .themeChanged on bridgekit's event channel (Events.swift).
//

import HotwireNative
import UIKit

public final class ThemeComponent: BridgeComponent {
    override public nonisolated class var name: String { "theme" }

    override public func onReceive(message: Message) {
        guard message.event == "connect" else {
            return logger.warning("Unknown theme event: \(message.event)")
        }
        let request: Theme.Request = message.data() ?? Theme.Request()
        Theme.apply(Theme.style(for: request.theme))
    }
}

@MainActor
enum Theme {
    struct Request: Decodable, Equatable {
        var theme: String?
    }

    static func style(for theme: String?) -> UIUserInterfaceStyle {
        switch theme {
        case "light": return .light
        case "dark": return .dark
        default: return .unspecified
        }
    }

    static var windows: () -> [UIWindow] = {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
    }

    static func apply(_ style: UIUserInterfaceStyle) {
        let windows = windows().filter { $0.overrideUserInterfaceStyle != style }
        guard !windows.isEmpty else { return }
        windows.forEach { $0.overrideUserInterfaceStyle = style }
        Bridgekit.post(.themeChanged, style)
    }
}
