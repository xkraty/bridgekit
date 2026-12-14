// The web version of "section-index": a strip of letters down the side of a
// list that jumps to a section on a tap and scrubs through them on a drag.
// Rendered by Bridgekit::SectionIndex; contract in
// docs/components/section-index.md. Where the app draws the native strip
// (bridgekit--section-index), bridgekit.css hides this one.
//
// A plain Stimulus controller, so it works in browsers. Each jump
// dispatches `bridgekit--section-index:change` with { title, target }, as
// the native strip's jumps do, and `bridgekit--section-index-web:change`,
// which Bridgekit::SectionIndex wires to the haptic component's play: in an
// app without the native strip, the web one still ticks.
//
// Entries are links to their sections (they work with no JavaScript) or
// dimmed spans; scrubbing over a span lands on the nearest link. A jump
// doesn't add a #hash history entry, so Back still leaves the screen.
import { Controller } from "@hotwired/stimulus"
import { entryAt, nearestLive, sectionOf } from "bridgekit/helpers/section_index"

export default class extends Controller {
  // The entries are bridgekit--section-index's targets: one set of markup
  // for both strips.
  get entryTargets() {
    return [ ...this.element.querySelectorAll('[data-bridgekit--section-index-target~="entry"]') ]
  }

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
    const target = sectionOf(entry)
    if (!target) return

    target.scrollIntoView({ block: "start" })
    if (focus) {
      if (!target.hasAttribute("tabindex")) target.setAttribute("tabindex", "-1")
      target.focus({ preventScroll: true })
    }
    const detail = { title: entry.textContent.trim(), target }
    this.dispatch("change", { detail, prefix: "bridgekit--section-index" })
    this.dispatch("change", { detail })
  }
}
