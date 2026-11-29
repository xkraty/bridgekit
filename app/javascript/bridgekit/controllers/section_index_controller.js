// The "section-index" component: a strip of letters down the side of a list
// that jumps to a section on a tap and scrubs through them on a drag.
// Rendered by Bridgekit::SectionIndex; contract in
// docs/components/section-index.md.
//
// A web control in every client, so a plain Stimulus controller, not a
// bridge component. Each jump dispatches `bridgekit--section-index:change`
// with { title, target }; Bridgekit::SectionIndex wires it to the haptic
// component's play, which only the apps load.
//
// Entries are links to their sections (they work with no JavaScript) or
// dimmed spans; scrubbing over a span lands on the nearest link. A jump
// doesn't add a #hash history entry, so Back still leaves the screen.
import { Controller } from "@hotwired/stimulus"
import { entryAt, nearestLive } from "bridgekit/helpers/section_index"

export default class extends Controller {
  static targets = ["entry"]

  connect() {
    this.current = null
    this.scrubbing = false
    this.abort = new AbortController()
    const options = { signal: this.abort.signal }
    this.element.addEventListener("pointerdown", event => this.start(event), options)
    this.element.addEventListener("pointermove", event => this.move(event), options)
    for (const type of ["pointerup", "pointercancel", "lostpointercapture"]) {
      this.element.addEventListener(type, () => { this.scrubbing = false }, options)
    }
    this.element.addEventListener("click", event => this.click(event), options)
  }

  disconnect() {
    this.abort.abort()
  }

  start(event) {
    if (event.pointerType === "mouse" && event.button !== 0) return
    this.element.setPointerCapture?.(event.pointerId)
    this.scrubbing = true
    this.current = null
    this.scrub(event.clientY)
  }

  move(event) {
    if (this.scrubbing) this.scrub(event.clientY)
  }

  scrub(y) {
    const entries = this.entryTargets
    if (entries.length === 0) return
    const top = entries[0].getBoundingClientRect().top
    const bottom = entries[entries.length - 1].getBoundingClientRect().bottom
    const index = nearestLive(entryAt(y, top, bottom, entries.length), entries.map(entry => Boolean(entry.hash)))
    if (index === null || index === this.current) return

    this.current = index
    this.jump(entries[index])
  }

  // A link's own click: a keyboard's Enter, or a tap where the pointer
  // events above already jumped. Either way no #hash navigation.
  click(event) {
    const link = event.target.closest?.("a")
    if (!link || !this.entryTargets.includes(link)) return

    event.preventDefault()
    const index = this.entryTargets.indexOf(link)
    if (event.detail !== 0 && index === this.current) return

    this.current = index
    this.jump(link, { focus: true })
  }

  jump(entry, { focus = false } = {}) {
    const target = this.sectionOf(entry)
    if (!target) return

    target.scrollIntoView({ block: "start" })
    if (focus) {
      if (!target.hasAttribute("tabindex")) target.setAttribute("tabindex", "-1")
      target.focus({ preventScroll: true })
    }
    this.dispatch("change", { detail: { title: entry.textContent.trim(), target } })
  }

  sectionOf(entry) {
    try {
      return document.getElementById(decodeURIComponent(entry.hash.slice(1)))
    } catch {
      return null
    }
  }
}
