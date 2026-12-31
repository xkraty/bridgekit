// The web half of the "pager" bridge component: swiping sideways between
// pages, drawn natively. Native halves:
// ios/Sources/Bridgekit/PagerComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/PagerComponent.kt.
// Rendered by Bridgekit::Pager; contract in docs/components/pager.md.
//
// Web → native:
//   "connect"    { previous, next, above, below, pull, release, position, rtl, haptic,
//                background, again }  the URLs on either side, or null; what is past the
//                top and the bottom ({ label, detail }, or null), and the
//                words shown while pulling there; the page's colour as
//                #rrggbb, or null; sent once the page is painted (so after every
//                page turned too) and when they change. again: is true on a
//                repeat, in case the first was dropped
//   "touch"      { turns, pulls, top, visible, at }  a finger went down:
//                whether dragging it sideways may turn the page, and up or
//                down may pull it past its end, where the pager starts in the
//                document and on screen, and the row there ({ value, y, past },
//                or null). iOS asks for it with bridgekit--pager:touch when
//                the page never got the touch: one that stopped its scrolling
//   "jump"       { visible }  the page itself is loading another: a link
//   "failed"     { leaving }  the page asked for couldn't be loaded
//   "refresh"    {}  the pages may have changed: those loaded ahead are loaded again
//   "disconnect" {}
// Native → web, as the reply to "connect", when a swipe or a pull is let go:
//   { direction: "previous" | "next" | "above" | "below" }  clicks that link; bridgekit--pager-web
//   loads it, and the new page's pager connects
//   { direction, url, html? }  the same, from an app with that page loaded:
//     what it is there, to show without asking the server again. The page may
//     be further than the next one, after several quick swipes
//   { url }  shows that page: the app was asked for it by a link outside
//   the pager. From another screen, the page finds it in sessionStorage
//   instead (askedElsewhere in helpers/pager.js)
//
// The native side plays the haptic itself. Inert in browsers.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { watchItems } from "bridgekit/helpers/items"
import { pageColor, touchPayload, visibleTop } from "bridgekit/helpers/pager"

export default class extends BridgeComponent {
  static component = "pager"
  static targets = ["nav", "previous", "next", "above", "below", "page"]
  static values = { haptic: String, position: Number, pull: String, release: String }

  connect() {
    super.connect()
    if (this.hasNavTarget) this.observer = watchItems(this.navTarget, () => this.#show(), { attributes: ["href", "data-detail"] })
    // On the document: short content leaves bare page below the pager, and a
    // finger there should turn it too.
    this.touched = event => this.send("touch", touchPayload(event, this.pageTarget))
    document.addEventListener("touchstart", this.touched, { passive: true, capture: true })
    this.pointed = ({ detail: { x, y } }) => {
      const target = document.elementFromPoint(x, y)
      if (target) this.touched({ target, touches: [ { clientY: y } ] })
    }
    document.addEventListener("bridgekit--pager:touch", this.pointed)
    // Two frames on, what connected is on screen: the native side takes its
    // picture of the page away then.
    requestAnimationFrame(() => requestAnimationFrame(() => {
      if (!this.element.isConnected) return
      this.#show()
      // The bridge drops a message whose URL isn't the web view's, which on
      // Android can lag behind the page's after a replaceState.
      this.repeat = setTimeout(() => this.#show({ again: true }), 300)
    }))
  }

  disconnect() {
    this.observer?.disconnect()
    clearTimeout(this.repeat)
    document.removeEventListener("touchstart", this.touched, { capture: true })
    document.removeEventListener("bridgekit--pager:touch", this.pointed)
    super.disconnect()
    this.send("disconnect")
  }

  // A swipe shows the page turning by itself; anything else that turns it (a
  // link, VoiceOver) is told, for the app to slide it.
  turning({ detail: { url, still } }) {
    // The page that shows, asked for again, only gets its new content.
    if (!this.swiped && !still && url !== location.href) this.send("jump", { visible: visibleTop(this.pageTarget) })
    this.swiped = false
  }

  refreshing() {
    this.send("refresh")
  }

  failed({ detail } = {}) {
    this.send("failed", { leaving: detail?.leaving === true })
  }

  #show({ again = false } = {}) {
    const data = {
      previous: this.hasPreviousTarget ? this.previousTarget.href : null,
      next: this.hasNextTarget ? this.nextTarget.href : null,
      above: this.#past("above"),
      below: this.#past("below"),
      pull: this.pullValue,
      release: this.releaseValue,
      position: this.hasPositionValue ? this.positionValue : null,
      rtl: getComputedStyle(this.element).direction === "rtl",
      haptic: this.hapticValue || null,
      background: pageColor(),
      // That this half takes a swipe's page by its URL.
      urls: true,
      again
    }
    this.send("connect", data, ({ data: { direction, url, html } }) => {
      if (url) {
        this.swiped = Boolean(direction)
        return document.dispatchEvent(new CustomEvent("bridgekit--pager:show", { detail: { url, html } }))
      }

      const link = this.targets.find(direction)
      if (!link) return this.failed()

      this.swiped = true
      link.click()
    })
  }

  #past(side) {
    const link = this.targets.find(side)
    return link ? { label: link.textContent.trim(), detail: link.dataset.detail || null } : null
  }
}
