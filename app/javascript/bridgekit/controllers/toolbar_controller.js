// The web half of the "toolbar" bridge component: native buttons in a bar
// along the bottom of the screen. Native halves:
// ios/Sources/Bridgekit/ToolbarComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ToolbarComponent.kt.
// Rendered by Bridgekit::Toolbar; contract in docs/components/toolbar.md.
//
// Web → native:
//   "connect"    { more, items: [{ title, iosIcon?, androidIcon?, placement: "bar" | "primary" | "more", enabled, label?, destructive? }] }
//                up to three bar items and one primary; sent on connect and
//                whenever an item, or the disabled state of its element or
//                click: target, changes
//   "disconnect" the native side removes the toolbar
// Native → web, as the reply to "connect":
//   { index }    the tapped item; this clicks its element
//
// Inert in browsers: the <nav> of buttons is the web version.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { ITEM_ATTRIBUTES, itemPayload, watchItems } from "bridgekit/helpers/items"
import { isEnabled, toolbarPayload } from "bridgekit/helpers/native"
import { STATE, clickTarget, watchClickTargets } from "bridgekit/helpers/targets"

export default class extends BridgeComponent {
  static component = "toolbar"
  static targets = ["item"]
  static values = { more: String }

  connect() {
    super.connect()
    this.observer = watchItems(this.element, () => this.#show(), { attributes: [ ...ITEM_ATTRIBUTES, "data-bridge-placement", "data-bridge-label", ...STATE ] })
    this.#show()
  }

  disconnect() {
    this.observer?.disconnect()
    this.targetObserver?.disconnect()
    super.disconnect()
    this.send("disconnect")
  }

  #show() {
    const elements = this.itemTargets
    const { shown, data } = toolbarPayload(elements.map(element => ({
      item: itemPayload(element),
      placement: element.dataset.bridgePlacement,
      enabled: isEnabled(element, clickTarget(element)),
      label: element.dataset.bridgeLabel === "true"
    })), this.moreValue)
    const kept = shown.map(index => elements[index])
    this.targetObserver?.disconnect()
    this.targetObserver = watchClickTargets(kept, () => this.#show())
    this.send("connect", data, ({ data }) => kept[data.index]?.click())
  }
}
