// Turns Bridgekit::Pager's page: loads another page's URL into the pager's
// Turbo Frame, so the rest of the screen stays, and replaces the page's URL
// with it, so a refresh or a return to the screen shows the same page.
//
// A plain Stimulus controller (not a bridge one): it is the pager in
// browsers, and in the apps the native swipe clicks the same links.
//
// Beside its own two links, any link or field on the page with
// data-bridgekit-pager-show="<the frame's id>" (Bridgekit::Pager.show) turns
// it; the link to the page that shows gets aria-current="page".
//
// Dispatches, all bubbling:
//   bridgekit--pager-web:turning  on the pager, when it starts to load one, with { url }
//   bridgekit--pager-web:change   on the frame, once the new page is in, with { url, label }
//   bridgekit--pager-web:failed   on the pager, when it couldn't be loaded
import { Controller } from "@hotwired/stimulus"
import { isPlainClick, rowShown, scrollToRow, visibleTop } from "bridgekit/helpers/pager"

export default class extends Controller {
  connect() {
    this.asked = event => this.#asked(event)
    this.align = ({ detail }) => this.#scrollTo(detail)
    for (const name of [ "click", "change" ]) document.addEventListener(name, this.asked)
    // From the native side, to a page loaded ahead: open where this one is.
    document.addEventListener("bridgekit--pager:align", this.align)
    // Going back to a saved page, Android gives it the URL the screen opened
    // with, not the one of the page turned to.
    const { bridgekitPagerShown: shown } = this.frame?.dataset ?? {}
    if (shown && shown !== location.href) history.replaceState(history.state, "", shown)
    this.#mark()
    if (window.scrollY === 0) this.#start()
  }

  disconnect() {
    for (const name of [ "click", "change" ]) document.removeEventListener(name, this.asked)
    document.removeEventListener("bridgekit--pager:align", this.align)
  }

  turn(event) {
    if (event.defaultPrevented || !isPlainClick(event) || !this.frame) return

    event.preventDefault()
    this.show(event.currentTarget.href)
  }

  // Loading the frame here rather than leaving a link to Turbo: a Turbo
  // action on a frame link makes it a full visit in Hotwire Native.
  show(href) {
    const frame = this.frame
    // A second click on the same link: the frame wouldn't load it again.
    if (this.loading?.signal.aborted === false && frame.src === href) return
    this.loading?.abort()
    this.loading = new AbortController()
    const { signal } = this.loading
    const on = (name, handler) => frame.addEventListener(name, event => event.target === frame && handler(event), { signal })
    const failed = () => {
      this.loading.abort()
      this.dispatch("failed")
    }
    let row = null

    on("turbo:before-frame-render", () => {
      row = rowShown(this.page, visibleTop(this.page))
      // Before the new content connects: the bridge drops a component's
      // message whose URL isn't the one the web view shows.
      history.replaceState(history.state, "", href)
      frame.dataset.bridgekitPagerShown = href
    })
    on("turbo:frame-render", () => {
      this.loading.abort()
      const pager = frame.querySelector(".bridgekit-pager")
      if (row) this.#scrollTo(row, pager?.querySelector(".bridgekit-pager__page"))
      this.dispatch("change", { target: frame, detail: { url: href, label: pager?.getAttribute("aria-label") || null } })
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
    this.dispatch("turning", { detail: { url: href } })
    // Left from a try that ended elsewhere, it wouldn't load again.
    if (frame.src === href) frame.removeAttribute("src")
    frame.src = href
  }

  get frame() {
    return this.element.closest("turbo-frame")
  }

  get page() {
    return this.element.querySelector(".bridgekit-pager__page")
  }

  #asked(event) {
    const asking = event.target.closest?.("[data-bridgekit-pager-show]")
    if (event.defaultPrevented || !this.frame || asking?.dataset.bridgekitPagerShow !== this.frame.id) return

    const { bridgekitPagerUrl: template } = asking.dataset
    if (event.type === "change") {
      if (template && asking.value) this.show(new URL(template.replaceAll("{value}", encodeURIComponent(asking.value)), location.href).href)
    } else if (asking.href && isPlainClick(event)) {
      event.preventDefault()
      this.show(asking.href)
    }
  }

  // The links above that lead to the page that shows.
  #mark() {
    if (!this.frame) return

    for (const link of document.querySelectorAll(`a[data-bridgekit-pager-show="${CSS.escape(this.frame.id)}"]`)) {
      link.toggleAttribute("aria-current", link.href === location.href)
      if (link.href === location.href) link.setAttribute("aria-current", "page")
    }
  }

  // Where a page asks to open: 8:00, say, with the night above it.
  #start() {
    const start = this.page?.querySelector("[data-bridgekit-pager-start]")
    if (start) window.scrollTo(0, start.getBoundingClientRect().top + window.scrollY - visibleTop(this.page) - (parseFloat(getComputedStyle(start).scrollMarginTop) || 0))
  }

  #scrollTo(row, page = this.page) {
    const y = page && scrollToRow(page, row)
    if (typeof y === "number") window.scrollTo(0, y)
  }
}
