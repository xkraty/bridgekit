// Copied from joemasilotti/bridge-components (MIT, Copyright (c) 2025 Joseph Masilotti)
// at 444ca73. See THIRD_PARTY_NOTICES.md.

package dev.bridgekit.bridgework.shared

import androidx.appcompat.app.AppCompatDelegate

// Posted when ThemeComponent detects a theme change.
// Value is @AppCompatDelegate.NightMode Int.
object Events {
    val themeDidChange = Bridgework.BridgeNotification<Int>("theme-did-change")
}
