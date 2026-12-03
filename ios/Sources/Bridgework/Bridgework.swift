// Copied from joemasilotti/bridge-components (MIT, Copyright (c) 2025 Joseph Masilotti)
// at 444ca73. See THIRD_PARTY_NOTICES.md.

import HotwireNative
import UIKit

public enum Bridgework {}

public extension Bridgework {
    static let coreComponents = [
        AlertComponent.self,
        ButtonComponent.self,
        FormComponent.self,
        ReviewPromptComponent.self,
        ShareComponent.self,
        ThemeComponent.self,
    ]

    static func color(_ named: String, hex: String? = nil) -> UIColor {
        UIColor(hex: hex) ??
            UIColor(named: "Bridgework\(named)Color") ??
            UIColor(named: "BridgeworkColor") ??
            UIColor.tintColor
    }
}
