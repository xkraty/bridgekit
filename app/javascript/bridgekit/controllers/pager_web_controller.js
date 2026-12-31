// Turns Bridgekit::Pager's page: loads another page's URL into the pager's
// Turbo Frame, so the rest of the screen stays, and replaces the page's URL
// with it, so a refresh or a return to the screen shows the same page.
//
// A plain Stimulus controller (not a bridge one): it is the pager in
// browsers, and in the apps the native swipe clicks the same links.
//
// The links above and below lead to a page of another kind of neighbour (the
// next person): it opens at its start, unless it has the same row.
//
// Beside its own links, any link or field on the page with
// data-bridgekit-pager-show="<the frame's id>" (Bridgekit::Pager.show) turns
// it; the link to the page that shows gets aria-current="page".
//
// The page that shows is loaded again in place, and the app told to do the
// same with those it has ahead, when it may have changed: on a Turbo page
// refresh (a broadcast), which on this page is the pager's alone; on a
// "bridgekit--pager:refresh" event on the document; and, for a page from more
// than 30 seconds ago, once it is turned or gone back to, or the app or the
// tab is.
//
// Dispatches, all bubbling:
//   bridgekit--pager-web:refreshing  on the pager, when what its pages say may have changed
//   bridgekit--pager-web:turning  on the pager, when it starts to load one, with { url, still }:
//     still when it isn't to be seen turning
//   bridgekit--pager-web:change   on the frame, once the new page is in, with { url, label }
//   bridgekit--pager-web:failed   on the pager, when it couldn't be loaded, with
//     { leaving }: whether what came instead is shown whole
import { Controller } from "@hotwired/stimulus"
import { askedElsewhere, isInUse, isOld, isPlainClick, loadedAt, pagerSource, rowShown, scrollToRow, visibleTop } from "bridgekit/helpers/pager"

// Whether this page was loaded, rather than visited by Turbo.
let isLoaded = true
globalThis.addEventListener?.("turbo:visit", () => { isLoaded = false })

// As this file runs before any controller connects, the page is still as it
// came. In a page loaded ahead, the native side asks for it.
const source = pagerSource(globalThis.document)
// That is also how this page knows that it is one, and nobody sees it change.
let isAhead = false
globalThis.document?.addEventListener("bridgekit--pager:source", ({ detail }) => {
  isAhead = true
  detail.html = source
})

// Going back to a saved page, Android gives it the URL the screen opened
// with, not the one of the page turned to. Put back before the page is drawn:
// the bridge drops what a component (a nav button, segments) sends as it
// connects if the URL changes right after.
globalThis.document?.addEventListener("turbo:before-render", ({ detail: { newBody } }) => {
  if (document.documentElement.hasAttribute("data-turbo-preview")) return

  const shown = newBody.querySelector("turbo-frame[data-bridgekit-pager-shown]")?.dataset.bridgekitPagerShown
  if (shown && shown !== location.href) history.replaceState(history.state, "", shown)
})

export default class extends Controller {
  connect() {
    this.asked = event => this.#asked(event)
    this.align = ({ detail }) => { detail.scroll = this.page && scrollToRow(this.page, detail) }
    for (const name of [ "click", "change" ]) document.addEventListener(name, this.asked)
    // From the native side, to a page loaded ahead: where is this row? It
    // does the scrolling, as it knows what covers the web view.
    document.addEventListener("bridgekit--pager:align", this.align)
    this.showAsked = ({ detail }) => { if (this.frame) this.show(detail.url, { html: detail.html }) }
    document.addEventListener("bridgekit--pager:show", this.showAsked)
    this.refresh = this.refresh.bind(this)
    document.addEventListener("bridgekit--pager:refresh", this.refresh)
    this.streamed = event => {
      if (event.target.getAttribute("action") !== "refresh" || !this.frame) return
      // Turbo would visit the URL the screen opened with as another page, and
      // in the apps open a screen for it.
      event.preventDefault()
      this.refresh()
    }
    document.addEventListener("turbo:before-stream-render", this.streamed)
    this.seen = () => { if (!document.hidden) this.#refreshIfOld() }
    document.addEventListener("visibilitychange", this.seen)
    if (this.frame) this.frame.dataset.bridgekitPagerLoaded ??= Date.now()
    this.#checkSoon()
    // For a saved page drawn without a turbo:before-render (above). Not in a
    // preview: the screen is opening again, and the page asked for is on its way.
    const { bridgekitPagerShown: shown } = this.frame?.dataset ?? {}
    const isPreview = document.documentElement.hasAttribute("data-turbo-preview")
    if (shown && shown !== location.href && !isPreview) history.replaceState(history.state, "", shown)
    if (!this.#resume()) this.#mark()
    if (window.scrollY === 0 && this.#startOf(this.page)) this.#start()
  }

  disconnect() {
    for (const name of [ "click", "change" ]) document.removeEventListener(name, this.asked)
    document.removeEventListener("bridgekit--pager:align", this.align)
    document.removeEventListener("bridgekit--pager:show", this.showAsked)
    document.removeEventListener("bridgekit--pager:refresh", this.refresh)
    document.removeEventListener("turbo:before-stream-render", this.streamed)
    document.removeEventListener("visibilitychange", this.seen)
    clearTimeout(this.check)
  }

  turn(event) {
    if (event.defaultPrevented || !isPlainClick(event) || !this.frame) return

    event.preventDefault()
    this.show(event.currentTarget.href, event.params)
  }

  // The page that shows, and those loaded ahead, may have changed.
  refresh() {
    if (isAhead || !this.frame || document.documentElement.hasAttribute("data-turbo-preview")) return

    // Until it is loaded again it counts as old, also when that has to wait.
    this.frame.dataset.bridgekitPagerLoaded = 0
    if (document.hidden) return

    this.dispatch("refreshing")
    // What is on its way may be from before.
    if (this.loading?.signal.aborted === false) this.isStale = true
    else if (!isInUse(this.page)) this.show(location.href, { refresh: true })
  }

  // Loading the frame here rather than leaving a link to Turbo: a Turbo
  // action on a frame link makes it a full visit in Hotwire Native.
  // html: the frame as a page loaded ahead has it, so it isn't fetched again.
  // refresh: the page that shows, which stays as it is where nothing changed.
  show(href, { fresh = false, still = false, html = null, refresh = false } = {}) {
    const frame = this.frame
    // A second click on the same link: the frame wouldn't load it again.
    if (this.loading?.signal.aborted === false && frame.src === href) return
    this.loading?.abort()
    this.loading = new AbortController()
    this.isStale = false
    const { signal } = this.loading
    const on = (name, handler) => frame.addEventListener(name, event => event.target === frame && handler(event), { signal })
    const failed = ({ leaving = false } = {}) => {
      this.loading.abort()
      if (!refresh || leaving) this.dispatch("failed", { detail: { leaving } })
      if (!refresh && !leaving) this.#checkSoon()
    }
    const opened = frame.dataset.bridgekitPagerOpened ??= location.href
    let row = null
    let isPlaced = refresh
    const place = () => {
      if (isPlaced) return
      isPlaced = true
      const page = frame.querySelector(".bridgekit-pager .bridgekit-pager__page")
      if (page && !(row && this.#scrollTo(row, page)) && fresh) this.#start(page)
    }

    // Turbo takes an answer it already has here, as from its own prefetches.
    // Without one, the page may be loading ahead still: Chromium would hold
    // this request back for that one, for 20 seconds, unless it skips the cache.
    on("turbo:before-fetch-request", ({ detail }) => {
      if (detail.url.href !== href) return
      if (!html) detail.fetchOptions.cache = "no-store"
      else detail.fetchRequest = { response: Promise.resolve(new Response(html, { headers: { "Content-Type": "text/html; charset=utf-8" } })) }
    })
    on("turbo:before-frame-render", ({ detail }) => {
      row = rowShown(this.page, visibleTop(this.page))
      // Before the new content connects: the bridge drops a component's
      // message whose URL isn't the one the web view shows.
      history.replaceState(history.state, "", href)
      frame.dataset.bridgekitPagerShown = href
      frame.dataset.bridgekitPagerLoaded = this.isStale ? 0 : loadedAt(html)
      this.#remember(opened, href)
      // Scrolled as it goes in: by turbo:frame-render it has been on screen
      // for a frame or two, where the other page was.
      const render = refresh && globalThis.Turbo?.morphTurboFrameElements || detail.render
      if (render) detail.render = (...elements) => {
        render(...elements)
        place()
      }
    })
    on("turbo:frame-render", () => {
      this.loading.abort()
      const pager = frame.querySelector(".bridgekit-pager")
      place()
      this.dispatch("change", { target: frame, detail: { url: href, label: pager?.getAttribute("aria-label") || null } })
      // A listener may have changed the links.
      this.#mark(frame)
      if (this.element.isConnected) this.#checkSoon()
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
      // An error is no reason to take away a page that is there.
      if (refresh && !event.detail.response.ok) return failed()
      failed({ leaving: true })
      event.detail.visit(event.detail.response)
    })
    if (!refresh) this.dispatch("turning", { detail: { url: href, still } })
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

  // Not at once: another swipe may follow, and Turbo has to be done with the frame.
  #checkSoon() {
    clearTimeout(this.check)
    this.check = setTimeout(() => this.#refreshIfOld(), 500)
  }

  #refreshIfOld() {
    if (this.frame && isOld(Number(this.frame.dataset.bridgekitPagerLoaded))) this.refresh()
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

  // Pull to refresh on Android loads the URL the screen opened with, whatever
  // the page's is now: the page turned to is kept for it, and shown again.
  #remember(opened, shown) {
    if (!/(Hotwire|Turbo) Native Android/.test(navigator.userAgent)) return

    const key = this.#keyFor(opened)
    if (opened === shown) sessionStorage.removeItem(key)
    else sessionStorage.setItem(key, shown)
  }

  // Whether another page is on its way instead of this one.
  #resume() {
    if (!this.frame || document.documentElement.hasAttribute("data-turbo-preview")) return false

    const asked = askedElsewhere(sessionStorage)
    if (asked) return this.#showInstead(asked)
    if (this.frame.dataset.bridgekitPagerOpened) return false

    const key = this.#keyFor(location.href)
    const shown = sessionStorage.getItem(key)
    if (!shown) return false
    // Opened again from another screen: it starts over.
    if (isLoaded) return this.#showInstead(shown)
    sessionStorage.removeItem(key)
    return false
  }

  // Of the page that came, nothing is seen before the other is there.
  #showInstead(url) {
    const { page } = this
    page.style.visibility = "hidden"
    this.element.addEventListener("bridgekit--pager-web:failed", () => {
      page.style.visibility = ""
      this.#mark()
    }, { once: true })
    this.#mark(this.frame, url)
    this.show(url, { still: true })
    return true
  }

  #keyFor(url) {
    return `bridgekit-pager:${this.frame.id}:${url}`
  }

  // The links above that lead to the page that shows.
  #mark(frame = this.frame, url = location.href) {
    if (!frame) return

    for (const link of document.querySelectorAll(`a[data-bridgekit-pager-show="${CSS.escape(frame.id)}"]`)) {
      link.toggleAttribute("aria-current", link.href === url)
      if (link.href === url) link.setAttribute("aria-current", "page")
    }
  }

  // Where a page asks to open: 8:00, say, with the night above it.
  #startOf(page) {
    return page?.querySelector("[data-bridgekit-pager-start]")
  }

  // Or else at its top, if that is scrolled away.
  #start(page = this.page) {
    const start = this.#startOf(page) ?? page
    window.scrollTo(0, start.getBoundingClientRect().top + window.scrollY - visibleTop(page) - (parseFloat(getComputedStyle(start).scrollMarginTop) || 0))
  }

  #scrollTo(row, page = this.page) {
    const y = page && scrollToRow(page, row)
    if (typeof y !== "number") return false
    window.scrollTo(0, y)
    return true
  }
}
