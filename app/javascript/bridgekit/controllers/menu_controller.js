// The web half of the "menu" bridge component: a native menu that opens
// from an element of the page. Native halves: ios/Sources/Bridgekit/MenuComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/MenuComponent.kt.
// Rendered by Bridgekit::Menu; contract in docs/components/menu.md.
//
// Web → native:
//   "show"  { title?, cancel?, items: [{ title, iosIcon?, androidIcon?, selected, destructive? }],
//             rect: { x, y, width, height }, scroll: { x, y } }
//           rect is the anchor's box in CSS px, relative to the viewport
// Native → web, as the reply to that "show":
//   { index }  the chosen item; this clicks its element. No reply when the
//              menu is dismissed.
//
// The anchor is the trigger (<summary>), or the element matching
// anchor-value, found when it's tapped, so it may come and go. A tap opens the
// menu; with on-value "long-press" a tap keeps its own action and a 500 ms
// press opens the menu. Browsers never load this: the <details> opens, or the
// app shows the <nav> of items.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { itemPayload } from "bridgekit/helpers/items"
import { anchorPayload, longPress } from "bridgekit/helpers/native"

export default class extends BridgeComponent {
  static component = "menu"
  static targets = ["item", "trigger", "list"]
  static values = { anchor: String, on: { type: String, default: "tap" } }

  connect() {
    super.connect()
    this.listeners = new AbortController()
    const options = { capture: true, signal: this.listeners.signal }

    document.addEventListener("click", event => this.#clicked(event), options)
    if (this.onValue === "long-press") {
      this.press = longPress(() => this.#open(this.pressed))
      document.addEventListener("pointerdown", event => this.#pointerDown(event), options)
      document.addEventListener("pointermove", event => this.press.move(event.clientX, event.clientY), options)
      for (const name of [ "pointerup", "pointercancel" ]) document.addEventListener(name, () => this.#released(), options)
      document.addEventListener("contextmenu", event => { if (this.#anchorOf(event.target)) event.preventDefault() }, options)
    }
  }

  disconnect() {
    this.listeners?.abort()
    this.press?.cancel()
    this.#restoreStyle()
    super.disconnect()
  }

  // Opens the menu from its anchor: for a page's own action, say a key.
  open(event) {
    event?.preventDefault()
    const anchor = this.#anchorOf(event?.target) || this.#anchors()[0]
    if (anchor) this.#open(anchor)
  }

  #clicked(event) {
    // The clicks this controller sends its own items, and any inside the
    // list, are the items' to handle, even when the list sits in an anchor.
    if (!event.isTrusted || (this.hasListTarget && this.listTarget.contains(event.target))) return
    const anchor = this.#anchorOf(event.target)
    if (!anchor) return
    if (this.onValue === "long-press") {
      if (!this.press.consumed()) return
    } else {
      this.#open(anchor)
    }
    event.preventDefault()
    event.stopPropagation()
  }

  #pointerDown(event) {
    const anchor = this.#anchorOf(event.target)
    if (!anchor || event.button > 0) return
    // No callout or text selection during the press; put back on release.
    this.#restoreStyle()
    this.savedStyle = { anchor, touchCallout: anchor.style.webkitTouchCallout, userSelect: anchor.style.userSelect, webkitUserSelect: anchor.style.webkitUserSelect }
    anchor.style.webkitTouchCallout = "none"
    anchor.style.webkitUserSelect = "none"
    anchor.style.userSelect = "none"
    this.pressed = anchor
    this.press.start(event.clientX, event.clientY)
  }

  #released() {
    this.press.cancel()
    this.#restoreStyle()
  }

  #restoreStyle() {
    if (!this.savedStyle) return
    const { anchor, touchCallout, userSelect, webkitUserSelect } = this.savedStyle
    anchor.style.webkitTouchCallout = touchCallout
    anchor.style.userSelect = userSelect
    anchor.style.webkitUserSelect = webkitUserSelect
    this.savedStyle = null
  }

  #anchorOf(node) {
    const element = node?.closest ? node : node?.parentElement
    if (!element) return null
    return this.#anchors().find(anchor => anchor.contains(element)) || null
  }

  #anchors() {
    if (this.anchorValue) return [ ...document.querySelectorAll(this.anchorValue) ]
    return this.hasTriggerTarget ? [ this.triggerTarget ] : []
  }

  #open(anchor) {
    if (!anchor?.isConnected) return
    const title = this.bridgeElement.bridgeAttribute("title")
    const cancel = this.bridgeElement.bridgeAttribute("cancel")
    const items = this.itemTargets.map(element => itemPayload(element))
    this.send("show", { title, cancel, items, ...anchorPayload(anchor) }, ({ data }) => {
      if (this.element.isConnected) this.itemTargets[data.index]?.click()
    })
  }
}
