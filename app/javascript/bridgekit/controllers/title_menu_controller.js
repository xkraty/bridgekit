// The web half of the "title-menu" bridge component: the navigation bar
// title becomes a dropdown. Native halves: ios/Sources/Bridgekit/TitleMenuComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/TitleMenuComponent.kt.
// Rendered by Bridgekit::TitleMenu; contract in docs/components/title-menu.md.
//
// Web → native:
//   "connect"    { title, placement, items: [{ title, detail?, iosIcon?, androidIcon?, selected, destructive? }] }
//                placement is "center" (the title) or "leading" (the bar's
//                leading side); a missing one is "center"
//                sent on connect and again whenever the items change
//   "disconnect" the native side puts the plain title back
// Native → web, as the reply to "connect":
//   { index }    the chosen item; this clicks its element, so the link's own
//                Turbo action (advance or replace) or the click: target runs
//
// Inert in browsers: a BridgeComponent only loads when the app advertises
// "title-menu", and bridgekit.css hides the <nav> only then. The items stay
// in the DOM (display: none) because they are what gets clicked.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { ITEM_ATTRIBUTES, itemPayload, watchItems } from "bridgekit/helpers/items"

export default class extends BridgeComponent {
  static component = "title-menu"
  static targets = ["item"]

  connect() {
    super.connect() // replays the message when Turbo restores a cached page
    // A morph that moves the menu (data-bridge-placement on the <nav>) resends it too.
    this.observer = watchItems(this.element, () => this.#show(), { attributes: [ ...ITEM_ATTRIBUTES, "data-bridge-placement" ] })
    this.#show()
  }

  disconnect() {
    this.observer?.disconnect()
    super.disconnect()
    this.send("disconnect")
  }

  #show() {
    const items = this.itemTargets.map(element => itemPayload(element))
    const title = this.bridgeElement.bridgeAttribute("title")
    const placement = this.bridgeElement.bridgeAttribute("placement") || "center"
    this.send("connect", { title, placement, items }, ({ data }) => {
      this.itemTargets[data.index]?.click()
    })
  }
}
