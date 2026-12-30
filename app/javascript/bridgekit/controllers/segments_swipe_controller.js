// Swiping between the segments of a Bridgekit::Segments or SegmentsBar given
// frame: and swipe: true. The frame follows the finger; past a third of its
// width, or on a flick, it leaves, the segment on that side is selected as a
// tap on it would (bridgekit--frame-segments), and its content comes in from
// the other side. Past the last segment it resists like a rubber band.
//
// Only a sideways drag is taken: up and down is the page's scroll, a drag
// from the screen's left edge the back gesture, and so is a drag to the right
// on the first segment, which has nothing before it. On the others
// bridgekit--swipe-gesture, on the same element, holds iOS 26's back swipe
// from anywhere off. What scrolls or swipes sideways by itself inside the
// frame (a carousel, a slider, a Bridgekit::Swipe row, [data-swipe="off"])
// keeps its own drags. With reduced motion nothing slides.
//
// A plain Stimulus controller, so it needs no app build and works on touch
// screens in browsers too. Contract: docs/components/segments.md.
import { Controller } from "@hotwired/stimulus"
import { rubberBand, turn } from "bridgekit/helpers/swipe"

const SLOP = 8 // how far a finger moves before the drag has a direction
const EDGE = 24 // a drag starting this close to the left edge goes back
const FLICK_WINDOW = 100 // ms before the release a flick's speed is measured over
const SLIDE = 200 // ms
const OWN_DRAGS = "input, textarea, select, [contenteditable], [data-controller~='bridgekit--swipe'], [data-swipe='off']"

export default class extends Controller {
  static values = { frame: String }

  connect() {
    this.#listeners = new AbortController()
    const signal = this.#listeners.signal
    const on = (name, listener, options = {}) => document.addEventListener(name, listener, { ...options, signal })
    on("pointerdown", (event) => this.#down(event))
    on("pointermove", (event) => this.#move(event))
    on("pointerup", (event) => this.#up(event))
    on("pointercancel", () => this.#cancel())
    // WebKit starts the page's scroll on a drag that drifts, then cancels the
    // pointer: only a non-passive touchmove can hold the page still.
    on("touchmove", (event) => { if (this.#drag?.sideways && event.cancelable) event.preventDefault() }, { passive: false })
    on("dragstart", (event) => { if (this.#drag) event.preventDefault() })
    on("click", (event) => this.#swallow(event), { capture: true })
    on("turbo:before-frame-render", (event) => this.#render(event))
    on("turbo:frame-load", (event) => this.#arrive(event))
    on("turbo:frame-missing", (event) => this.#giveUp(event))
    on("turbo:fetch-request-error", (event) => this.#giveUp(event))
    this.#selected = new MutationObserver(() => this.#holdBack())
    this.#selected.observe(this.element, { subtree: true, attributes: true, attributeFilter: [ "data-bridge-selected" ] })
    this.#holdBack()
    this.#touchAction = document.body.style.touchAction
    document.body.style.touchAction = "pan-y pinch-zoom"
  }

  disconnect() {
    this.#listeners.abort()
    this.#selected.disconnect()
    document.body.style.touchAction = this.#touchAction
    if (this.#drag || this.#turning) this.#place(0)
    this.#drag = this.#turning = null
  }

  #listeners = null
  #selected = null
  #touchAction = ""
  #drag = null
  #turning = null
  #dragged = false

  #down(event) {
    this.#dragged = false
    if (!event.isPrimary) { this.#cancel(); return }
    if (this.#turning || event.pointerType === "mouse" || event.clientX < EDGE || !this.#takes(event.target)) return

    this.#drag = { x: event.clientX, y: event.clientY, pointer: event.pointerId, sideways: false, by: 0,
                   samples: [ { x: event.clientX, t: event.timeStamp } ] }
  }

  #move(event) {
    const drag = this.#drag
    if (!drag || event.pointerId !== drag.pointer) return

    const dx = event.clientX - drag.x
    const dy = event.clientY - drag.y
    if (!drag.sideways) {
      if (Math.abs(dy) > SLOP && Math.abs(dy) >= Math.abs(dx)) { this.#drag = null; return }
      if (Math.abs(dx) <= SLOP) return
      if (dx > 0 && !this.#item(-1)) { this.#drag = null; return } // the back swipe's

      drag.sideways = true
    }

    drag.samples.push({ x: event.clientX, t: event.timeStamp })
    while (drag.samples.length > 2 && event.timeStamp - drag.samples[0].t > FLICK_WINDOW) drag.samples.shift()

    drag.by = dx
    if (!this.#still) this.#place(this.#item(dx > 0 ? -1 : 1) ? dx : rubberBand(dx, this.#width))
  }

  #up(event) {
    const drag = this.#drag
    if (!drag || event.pointerId !== drag.pointer) return

    this.#drag = null
    if (!drag.sideways) return

    this.#dragged = true
    const step = turn(drag.by, this.#velocity(drag, event), this.#width)
    const item = step && this.#item(step)
    if (item) this.#go(item, step)
    else this.#slide(0)
  }

  #cancel() {
    if (this.#drag?.sideways) this.#slide(0)
    this.#drag = null
  }

  // The click a drag ends in is not a tap on what is under it.
  #swallow(event) {
    if (!this.#dragged || !event.isTrusted) return

    this.#dragged = false
    event.preventDefault()
    event.stopPropagation()
  }

  #go(item, step) {
    const away = -step * this.#width
    this.#turning = { from: -away, out: this.#slide(away) }
    item.click()
  }

  // The next segment waits for this one to be out, and starts on the other side.
  async #render(event) {
    const turning = this.#turning
    if (event.target !== this.#frame || !turning) return

    event.preventDefault()
    await turning.out
    if (!this.#still) this.#place(turning.from)
    event.detail.resume()
  }

  #arrive({ target }) {
    if (target !== this.#frame || !this.#turning) return

    this.#turning = null
    this.#slide(0)
  }

  // Offline, or no such frame in the answer: what was there comes back.
  #giveUp({ target }) {
    if (target === this.#frame) this.#arrive({ target })
  }

  // On the first segment a swipe to the right goes back, as on any screen.
  #holdBack() {
    this.element.setAttribute("data-bridgekit--swipe-gesture-off-value", String(!this.#item(-1)))
  }

  // The frame, or the blank page around it, unless what is under the finger
  // drags sideways by itself.
  #takes(target) {
    const frame = this.#frame
    if (!frame || !(frame.contains(target) || target.contains(frame))) return false
    if (target.closest(OWN_DRAGS)) return false

    for (let element = target; element && element !== frame && frame.contains(element); element = element.parentElement) {
      if (element.scrollWidth > element.clientWidth && /auto|scroll/.test(getComputedStyle(element).overflowX)) return false
    }
    return true
  }

  // The segment `step` places from the selected one.
  #item(step) {
    const items = [ ...this.element.querySelectorAll("[data-turbo-frame][href]") ]
    const selected = items.findIndex((item) => item.dataset.bridgeSelected === "true")
    return selected < 0 ? null : items[selected + step] ?? null
  }

  // px/ms, + to the right; 0 when the finger stopped before letting go.
  #velocity(drag, event) {
    const first = drag.samples[0]
    const last = drag.samples[drag.samples.length - 1]
    if (event.timeStamp - last.t > FLICK_WINDOW || last.t <= first.t) return 0
    return (last.x - first.x) / (last.t - first.t)
  }

  #place(x) {
    const frame = this.#frame
    if (!frame) return

    // A frame is inline until styled, and inline boxes don't move.
    if (getComputedStyle(frame).display === "inline") frame.style.display = "block"
    frame.style.transition = "none"
    frame.style.transform = x ? `translateX(${x}px)` : ""
    frame.parentElement.style.overflowX = x ? "clip" : ""
  }

  async #slide(x) {
    const frame = this.#frame
    if (this.#still || !frame) return this.#place(0)

    frame.getBoundingClientRect() // the starting place counts before the transition
    frame.style.transition = `transform ${SLIDE}ms cubic-bezier(.2, .8, .3, 1)`
    frame.style.transform = `translateX(${x}px)`
    await new Promise((done) => setTimeout(done, SLIDE))
    if (x === 0 && !this.#drag?.sideways && !this.#turning) this.#place(0)
  }

  get #frame() {
    return document.getElementById(this.frameValue)
  }

  // How far out is out: the room around the frame too, or a strip of it stays.
  get #width() {
    return this.#frame?.parentElement.clientWidth || window.innerWidth
  }

  get #still() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }
}
