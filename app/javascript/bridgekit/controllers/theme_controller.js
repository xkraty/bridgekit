// The web half of the "theme" bridge component: forces light or dark mode
// in the app from the page. Native halves: ios/Sources/Bridgekit/ThemeComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/ThemeComponent.kt.
// Contract in docs/components/theme.md. Based on the theme controller of
// joemasilotti/bridge-components (MIT, see THIRD_PARTY_NOTICES.md).
//
// Web → native:
//   "connect"  { theme: "light" | "dark" | "" }  on connect and whenever
//              theme-value changes; "" follows the system
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "theme"
  static values = { theme: String }

  #connected = false

  connect() {
    super.connect()
    this.#connected = true
    this.#send()
  }

  disconnect() {
    this.#connected = false
    super.disconnect()
  }

  // Stimulus calls this before connect too; connect sends the first one.
  themeValueChanged() {
    if (this.#connected) this.#send()
  }

  #send() {
    this.send("connect", { theme: this.themeValue })
  }
}
