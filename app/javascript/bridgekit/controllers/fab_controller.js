// The web half of the "fab" bridge component: the page's primary action as
// a native floating action button. Native halves: ios/Sources/Bridgekit/FabComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/FabComponent.kt.
// Rendered by Bridgekit::Fab; contract in docs/components/fab.md.
//
// Web → native:
//   "connect"    { title, iosIcon?, androidIcon?, extended, color? }
//                sent on connect and whenever the item's attributes change
//   "disconnect" the native side removes the button
// Native → web, as the reply to "connect":
//   {}           the button was tapped; this clicks the item
//
// Inert in browsers: the link or button is the web version.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { itemPayload, watchItems } from "bridgekit/helpers/items"

export default class extends BridgeComponent {
  static component = "fab"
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
    const { title, iosIcon, androidIcon, color } = itemPayload(this.itemTarget)
    const extended = this.element.dataset.bridgeExtended === "true"
    this.send("connect", { title, iosIcon, androidIcon, extended, ...(color ? { color } : {}) }, () => this.itemTarget.click())
  }
}
