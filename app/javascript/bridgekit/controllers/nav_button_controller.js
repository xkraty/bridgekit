// The web half of the "nav-button" bridge component: native buttons in the
// navigation bar, up to two a side. Native halves:
// ios/Sources/Bridgekit/NavButtonComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/NavButtonComponent.kt.
// Rendered by Bridgekit::NavButtons; contract in docs/components/nav-button.md.
//
// Web → native:
//   "connect"    { buttons: [{ title, iosIcon?, androidIcon?, side: "left" | "right", enabled }] }
//                at most two a side; sent on connect and whenever a button,
//                or the disabled state of its element or click: target, changes
//   "disconnect" the native side removes its buttons
// Native → web, as the reply to "connect":
//   { index }    the tapped button; this clicks its element
//
// Inert in browsers, like title-menu: the <nav> of buttons is the web version.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { ITEM_ATTRIBUTES, itemPayload, watchItems } from "bridgekit/helpers/items"
import { isEnabled } from "bridgekit/helpers/native"

const LIMIT = 2
const STATE = ["disabled", "aria-disabled"]

export default class extends BridgeComponent {
  static component = "nav-button"
  static targets = ["item"]

  connect() {
    super.connect()
    this.observer = watchItems(this.element, () => this.#show(), { attributes: [ ...ITEM_ATTRIBUTES, "data-bridge-side", ...STATE ] })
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
      return { ...button, side: this.#side(element), enabled: isEnabled(element, this.#target(element)) }
    })
    this.#watchTargets(shown)
    this.send("connect", { buttons }, ({ data }) => shown[data.index]?.click())
  }

  #side(element) {
    return element.dataset.bridgeSide === "left" ? "left" : "right"
  }

  // A click: button greys out with the element it clicks (a form's submit,
  // which Turbo disables while the form submits).
  #target(element) {
    const selector = element.getAttribute("data-bridgekit--click-selector-value")
    return selector ? document.querySelector(selector) : null
  }

  // Watched through the document, by selector, so a target a Turbo Stream
  // replaced is still watched.
  #watchTargets(elements) {
    this.targetObserver?.disconnect()
    const selectors = elements.map(element => element.getAttribute("data-bridgekit--click-selector-value")).filter(Boolean)
    if (!selectors.length) return
    this.targetObserver = new MutationObserver(mutations => {
      if (mutations.some(({ target }) => selectors.some(selector => target.matches?.(selector)))) this.#show()
    })
    this.targetObserver.observe(document.documentElement, { subtree: true, attributes: true, attributeFilter: STATE })
  }
}
