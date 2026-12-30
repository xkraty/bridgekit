// Turns Bridgekit::Pager's page: loads the neighbour's URL into the pager's
// Turbo Frame, so the rest of the screen stays, and replaces the page's URL
// with it, so a refresh or a return to the screen shows the same page.
//
// A plain Stimulus controller (not a bridge one): it is the pager in
// browsers, and in the apps the native swipe clicks the same links.
//
// Dispatches, both bubbling:
//   bridgekit--pager-web:change  on the frame, once the new page is in, with { url, label }
//   bridgekit--pager-web:failed  on the pager, when it couldn't be loaded
import { Controller } from "@hotwired/stimulus"
import { isPlainClick } from "bridgekit/helpers/pager"

export default class extends Controller {
  turn(event) {
    const { href } = event.currentTarget
    const frame = this.element.closest("turbo-frame")
    if (event.defaultPrevented || !isPlainClick(event) || !frame) return

    // Loading the frame here rather than leaving the link to Turbo: a Turbo
    // action on a frame link makes it a full visit in Hotwire Native.
    event.preventDefault()
    // A second click on the same link: the frame wouldn't load it again.
    if (this.turning?.signal.aborted === false && frame.src === href) return
    this.turning?.abort()
    this.turning = new AbortController()
    const { signal } = this.turning
    const on = (name, handler) => frame.addEventListener(name, event => event.target === frame && handler(event), { signal })
    const failed = () => {
      this.turning.abort()
      this.dispatch("failed")
    }

    // Before the new content connects: the bridge drops a component's message
    // whose URL isn't the one the web view shows.
    on("turbo:before-frame-render", () => history.replaceState(history.state, "", href))
    on("turbo:frame-render", () => {
      this.turning.abort()
      const label = frame.querySelector(".bridgekit-pager")?.getAttribute("aria-label") || null
      this.dispatch("change", { target: frame, detail: { url: href, label } })
    })
    on("turbo:fetch-request-error", () => {
      // A frame left with a src it never loaded would load it later, when
      // the page is restored.
      frame.removeAttribute("src")
      failed()
    })
    // The answer has no such pager: a sign-in page, an error. Show it whole.
    on("turbo:frame-missing", event => {
      event.preventDefault()
      failed()
      event.detail.visit(event.detail.response)
    })
    // Left from a try that ended elsewhere, it wouldn't load again.
    if (frame.src === href) frame.removeAttribute("src")
    frame.src = href
  }
}
