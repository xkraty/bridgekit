// The web half of the "overscroll" bridge component: the colours behind the
// page past its top and bottom edges. Native half:
// ios/Sources/Bridgekit/OverscrollComponent.swift (Android stretches the
// page, so there is nothing to colour). Rendered by Bridgekit::Overscroll;
// contract in docs/components/overscroll.md.
//
// Web → native:
//   "connect"    { top, topDark?, bottom, bottomDark? }  on connect, on a
//                cache restore and when a colour changes
//   "disconnect" the web view's own colour comes back
// No reply. Inert in browsers, where the element is hidden.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "overscroll"
  static values = { top: String, topDark: String, bottom: String, bottomDark: String }

  #connected = false

  connect() {
    super.connect()
    this.#connected = true
    this.#send()
  }

  disconnect() {
    this.#connected = false
    super.disconnect()
    this.send("disconnect")
  }

  topValueChanged() { this.#changed() }
  topDarkValueChanged() { this.#changed() }
  bottomValueChanged() { this.#changed() }
  bottomDarkValueChanged() { this.#changed() }

  #changed() {
    if (this.#connected) this.#send()
  }

  #send() {
    const colors = { top: this.topValue, bottom: this.bottomValue }
    if (this.topDarkValue) colors.topDark = this.topDarkValue
    if (this.bottomDarkValue) colors.bottomDark = this.bottomDarkValue
    this.send("connect", colors)
  }
}
