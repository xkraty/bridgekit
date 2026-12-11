// The web half of the "share" bridge component: a share button in the
// navigation bar, or the share sheet from a tap of the page's. Native
// halves: ios/Sources/Bridgekit/ShareComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ShareComponent.kt. Contract
// in docs/components/share.md. Based on the share controller of
// joemasilotti/bridge-components (MIT, see THIRD_PARTY_NOTICES.md).
//
// Web → native:
//   "connect"     { url, color? }  unless hidden-value: the bar's button
//   "share"       { url }          the `share` action: the sheet now
//   "disconnect"  {}
//
// url is data-bridge-url, else the page's; color is data-bridge-color.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "share"
  static values = { hidden: Boolean }

  connect() {
    super.connect()
    if (!this.hiddenValue) {
      const color = this.bridgeElement.bridgeAttribute("color")
      this.send("connect", { url: this.#url, ...(color ? { color } : {}) })
    }
  }

  disconnect() {
    if (!this.hiddenValue) this.send("disconnect", {})
    super.disconnect()
  }

  share(event) {
    event?.preventDefault()
    this.send("share", { url: this.#url })
  }

  get #url() {
    return this.bridgeElement.bridgeAttribute("url") || window.location.href
  }
}
