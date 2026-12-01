// The web half of the "tab-action" bridge component: the app's one special
// action as the round button beside iOS 26's tab bar, or a floating button
// where the phone can't draw that. Native halves: ios/Sources/Bridgekit/TabActionComponent.swift
// and, as a fab, android/bridgekit/src/main/java/dev/bridgekit/FabComponent.kt.
// Rendered by Bridgekit::TabAction; contract in docs/components/tab-action.md.
//
// Web → native:
//   "connect"    { title, iosIcon?, androidIcon?, iosTint?, iosIconSize?, url? }
//                sent on connect and whenever the item's attributes change;
//                url is the link's, absolute
//   "disconnect" the page no longer asks for it
// Native → web, as the reply to "connect":
//   {}           the button was tapped; this clicks the item
//
// Inert in browsers: the link or button is the web version.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { itemPayload, watchItems } from "bridgekit/helpers/items"
import { tabActionPayload } from "bridgekit/helpers/native"

export default class extends BridgeComponent {
  static component = "tab-action"
  static targets = ["item"]

  connect() {
    super.connect()
    this.observer = watchItems(this.element, () => this.#show())
    this.#show()
  }

  disconnect() {
    this.observer?.disconnect()
    super.disconnect()
    this.send("disconnect")
  }

  #show() {
    if (!this.hasItemTarget) return
    const payload = tabActionPayload(this.element.dataset, itemPayload(this.itemTarget), this.itemTarget.href)
    this.send("connect", payload, () => this.itemTarget.click())
  }
}
