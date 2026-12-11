// The web half of the "tab-badge" bridge component: a badge on one of the
// app's native tabs. Native halves: ios/Sources/Bridgekit/TabBadgeComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/TabBadgeComponent.kt.
// Rendered by Bridgekit::TabBadge; contract in docs/components/tab-badge.md.
//
// Web → native:
//   "set"  { tab, value }  tab from 0; value "" clears the badge. Sent on
//          connect, on a cache restore and when either changes.
// No reply. The badge is the app's, not the page's: leaving the page keeps
// it. Inert in browsers, where the element is hidden.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "tab-badge"
  static values = { tab: Number, value: String }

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

  tabValueChanged() {
    if (this.#connected) this.#send()
  }

  valueValueChanged() {
    if (this.#connected) this.#send()
  }

  #send() {
    const value = this.valueValue.trim()
    this.send("set", { tab: this.tabValue, value: value === "0" ? "" : value })
  }
}
