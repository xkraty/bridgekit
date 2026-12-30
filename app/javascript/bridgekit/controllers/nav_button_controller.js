// The web half of the "nav-button" bridge component: native buttons in the
// navigation bar, up to three a side. Native halves:
// ios/Sources/Bridgekit/NavButtonComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/NavButtonComponent.kt.
// Rendered by Bridgekit::NavButtons; contract in docs/components/nav-button.md.
//
// Web → native:
//   "connect"    { buttons: [{ title, iosIcon?, androidIcon?, side: "left" | "right", enabled, selected?,
//                  items?: [{ title, iosIcon?, androidIcon?, destructive? }] }] }
//                at most three a side; sent on connect and whenever a button,
//                or the disabled state of its element or click: target, changes.
//                A button with items opens a native menu of them.
//   "disconnect" the native side removes its buttons
// Native → web, as the reply to "connect":
//   { index }       the tapped button; this clicks its element
//   { index, item } the chosen item of a menu button; this clicks the item's element
//
// Inert in browsers, like title-menu: the <nav> of buttons is the web version.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { ITEM_ATTRIBUTES, itemPayload, watchItems } from "bridgekit/helpers/items"
import { menuItems, navButtonChoice } from "bridgekit/helpers/nav_button"
import { isEnabled } from "bridgekit/helpers/native"
import { STATE, clickTarget, watchClickTargets } from "bridgekit/helpers/targets"

const LIMIT = 3

export default class extends BridgeComponent {
  static component = "nav-button"
  static targets = ["item"]

  connect() {
    super.connect()
    this.observer = watchItems(this.element, () => this.#show(), { attributes: [ ...ITEM_ATTRIBUTES, "data-bridge-side", "data-bridge-menu", ...STATE ] })
    this.#show()
  }

  disconnect() {
    this.observer?.disconnect()
    this.targetObserver?.disconnect()
    super.disconnect()
    this.send("disconnect")
  }

  #show() {
    const counts = { left: 0, right: 0 }
    const shown = this.itemTargets.filter(element => {
      const side = this.#side(element)
      return ++counts[side] <= LIMIT
    })
    const buttons = shown.map(element => {
      const { selected, ...button } = itemPayload(element, { destructive: false })
      const payload = { ...button, side: this.#side(element), enabled: isEnabled(element, clickTarget(element)) }
      if (selected) payload.selected = true
      const items = menuItems(element)
      if (items) payload.items = items.map(item => {
        const { selected, ...choice } = itemPayload(item)
        return choice
      })
      return payload
    })
    this.targetObserver?.disconnect()
    this.targetObserver = watchClickTargets(shown, () => this.#show())
    this.send("connect", { buttons }, ({ data }) => navButtonChoice(shown, data)?.click())
  }

  #side(element) {
    return element.dataset.bridgeSide === "left" ? "left" : "right"
  }
}
