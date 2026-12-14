// The web half of the "section-index" bridge component: the strip of letters
// down the side of a long list, drawn natively. Native halves:
// ios/Sources/Bridgekit/SectionIndexComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/SectionIndexComponent.kt.
// Rendered by Bridgekit::SectionIndex; contract in docs/components/section-index.md.
//
// Web → native:
//   "connect"    { label, haptic?, entries: [{ title, label?, live }] }
//                sent on connect and whenever the entries change
//   "disconnect" the native side removes the strip
// Native → web, as the reply to "connect", once per jump:
//   { index }    scrolls that entry's section to the top and dispatches
//                bridgekit--section-index:change with { title, target }
//
// The native side plays the haptic itself. Inert in browsers, where
// bridgekit--section-index-web is the strip.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { watchItems } from "bridgekit/helpers/items"
import { entryPayload, sectionOf } from "bridgekit/helpers/section_index"

export default class extends BridgeComponent {
  static component = "section-index"
  static targets = ["entry"]
  static values = { haptic: String }

  connect() {
    super.connect()
    this.observer = watchItems(this.element, () => this.#show(), { attributes: ["href", "aria-label"] })
    this.#show()
  }

  disconnect() {
    this.observer?.disconnect()
    super.disconnect()
    this.send("disconnect")
  }

  #show() {
    const data = {
      label: this.element.getAttribute("aria-label"),
      haptic: this.hapticValue || null,
      entries: this.entryTargets.map(entryPayload)
    }
    this.send("connect", data, ({ data }) => this.#jump(this.entryTargets[data.index]))
  }

  #jump(entry) {
    const target = sectionOf(entry)
    if (!target) return

    target.scrollIntoView({ block: "start" })
    this.dispatch("change", { detail: { title: entry.textContent.trim(), target } })
  }
}
