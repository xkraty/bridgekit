// The web half of the "segments" bridge component: up to three segmented
// buttons at the top of the screen. Native halves: ios/Sources/Bridgekit/SegmentsComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/SegmentsComponent.kt.
// Rendered by Bridgekit::Segments; contract in docs/components/segments.md.
//
// Web → native:
//   "connect"    { title, items: [{ title, iosIcon?, androidIcon?, selected }] }
//                at most 3 items; sent on connect and whenever they change
//   "disconnect" the native side puts the plain title back
// Native → web, as the reply to "connect":
//   { index }    the tapped segment; this clicks its element. Bridgekit::Segments
//                renders every href item with data-turbo-action="replace", so
//                switching never stacks a back step.
//
// With Bridgekit::Segments.new(frame:) the items load a Turbo Frame instead,
// and bridgekit--frame-segments (a plain controller) selects the tapped one.
//
// Inert in browsers, like title-menu.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { itemPayload, watchItems } from "bridgekit/helpers/items"

export default class extends BridgeComponent {
  static component = "segments"
  static targets = ["item"]
  static limit = 3 // segments-bar, built on this one, takes more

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
    const items = this.itemTargets.slice(0, this.constructor.limit).map(element => itemPayload(element, { destructive: false }))
    this.send("connect", { title: this.bridgeElement.bridgeAttribute("title"), items }, ({ data }) => {
      this.itemTargets[data.index]?.click()
    })
  }
}
