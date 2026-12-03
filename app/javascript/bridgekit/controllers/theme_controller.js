// Copied from joemasilotti/bridge-components (MIT, Copyright (c) 2025 Joseph Masilotti),
// web/controllers/theme_controller.js at 444ca73. See THIRD_PARTY_NOTICES.md.

import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "theme"

  static values = {
    theme: String
  }

  connect() {
    super.connect()
    this.#setTheme()
  }

  themeValueChanged() {
    this.#setTheme()
  }

  #setTheme() {
    const theme = this.themeValue
    this.send("connect", { theme })
  }
}
