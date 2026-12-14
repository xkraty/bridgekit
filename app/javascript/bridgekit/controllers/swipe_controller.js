import { Controller } from "@hotwired/stimulus"
import { settle } from "bridgekit/helpers/swipe"

// Swipe actions on any content (Bridgekit::Swipe), as iOS lists have them. The
// content follows the finger sideways; the actions underneath grow with it.
// Released past half of one side's actions, or flicked (a quick swipe of
// any length, as iOS lists take it), that side stays open; dragged
// further than all of them, the content resists like a rubber band (iOS's
// own formula). A leading action with data-full runs on a long swipe: past
// its threshold it takes the whole width, `armed` fires (a haptic in the
// apps), and letting go there follows it. Only a sideways drag is taken: up
// and down is the page's scroll (touch-action: pan-y), and a drag from the
// screen's left edge is the back gesture. A drag ends in a click on the
// content, which is swallowed; a tap on the content while open just closes.
// Opening one closes any other (the `opened` event on window).
//
// With reduced motion nothing animates: the content jumps to open or shut.
//
// A plain Stimulus controller, so it works in browsers too. In the apps the
// bridgekit--haptic controller Bridgekit::Swipe adds plays a selection tick
// on `armed`, and the confirm component shows an action's confirm natively.
// Contract: docs/components/swipe.md.
//
// Identifier:  bridgekit--swipe
// Targets:     surface, leading, trailing, action
// Events:      bridgekit--swipe:armed { armed: "leading" | "trailing" | "full" },
//              bridgekit--swipe:opened { element }
// Owned by:    Bridgekit::Swipe

// How far a finger moves before the drag counts as sideways or as a scroll.
const SLOP = 8
// A drag starting this close to the left edge is the back gesture.
const EDGE = 24
// How far past all the leading actions a long swipe runs the full one.
const FULL = 90
// How long before the release the flick's speed is measured over (ms).
const FLICK_WINDOW = 100

export default class extends Controller {
  static targets = [ "surface", "leading", "trailing", "action" ]

  // Rebuilt on every connect, morphs included: nothing survives from before.
  connect() {
    this.#offset = 0
    this.#drag = null
    this.#dragged = false
    this.#paint(0, false)
    // WebKit starts the page's vertical scroll on a drag that drifts a
    // little, then cancels the pointer: a sideways drag holds the page
    // still instead. Only a non-passive touchmove can.
    this.#touch = new AbortController()
    this.surfaceTarget.addEventListener("touchmove", (event) => this.#holdScroll(event),
                                        { passive: false, signal: this.#touch.signal })
  }

  disconnect() {
    this.#touch?.abort()
    this.#outside?.abort()
    clearTimeout(this.#full)
    this.#drag = null
    this.#dragged = false
  }

  down(event) {
    this.#dragged = false
    if (event.button !== 0 || event.clientX < EDGE) return

    this.#drag = { x: event.clientX, y: event.clientY, from: this.#offset, sideways: false, pointer: event.pointerId, armed: null,
                   samples: [ { x: event.clientX, t: event.timeStamp } ] }
  }

  move(event) {
    const drag = this.#drag
    if (!drag || event.pointerId !== drag.pointer) return

    const dx = event.clientX - drag.x
    const dy = event.clientY - drag.y
    if (!drag.sideways) {
      if (Math.abs(dy) > SLOP && Math.abs(dy) >= Math.abs(dx)) { this.#drag = null; return }
      if (Math.abs(dx) <= SLOP) return

      drag.sideways = true
      this.surfaceTarget.setPointerCapture(event.pointerId)
    }

    drag.samples.push({ x: event.clientX, t: event.timeStamp })
    while (drag.samples.length > 2 && event.timeStamp - drag.samples[0].t > FLICK_WINDOW) drag.samples.shift()

    const offset = this.#resist(drag.from + dx)
    this.#offset = offset
    this.#paint(offset, false)

    const armed = this.#armedAt(offset)
    if (armed !== drag.armed) {
      drag.armed = armed
      this.#fullOn(armed === "full")
      if (armed) this.dispatch("armed", { detail: { armed } })
    }
  }

  up(event) {
    const drag = this.#drag
    if (!drag || event.pointerId !== drag.pointer) return

    this.#drag = null
    if (!drag.sideways) {
      // A tap on the content while open closes it instead of following it.
      if (this.#offset !== 0) { this.#dragged = true; this.close() }
      return
    }

    this.#dragged = true
    if (drag.armed === "full") return this.#runFull()

    const side = settle(this.#offset, this.#velocity(drag, event), this.#width("leading"), this.#width("trailing"))
    if (side === "leading") this.#open(this.#width("leading"))
    else if (side === "trailing") this.#open(-this.#width("trailing"))
    else this.close()
  }

  cancel() {
    this.#drag = null
    this.close()
  }

  // A drag (or the tap that closes) ends in a click on the content; it
  // isn't a tap on what is under it.
  swallow(event) {
    if (!this.#dragged) return

    this.#dragged = false
    event.preventDefault()
    event.stopPropagation()
  }

  close() {
    this.#offset = 0
    this.#fullOn(false)
    this.#paint(0, true)
    this.#outside?.abort()
  }

  // Another one opened on the page: this one shuts.
  closeUnlessMine({ detail: { element } }) {
    if (element !== this.element && this.#offset !== 0) this.close()
  }

  #offset = 0
  #drag = null
  #dragged = false
  #outside = null
  #full = null
  #touch = null

  // Once the drag is sideways, or heads more sideways than down from the
  // start, the page mustn't scroll under it.
  #holdScroll(event) {
    const drag = this.#drag
    const touch = event.touches[0]
    if (!drag || !touch || event.touches.length > 1 || !event.cancelable) return

    const dx = Math.abs(touch.clientX - drag.x)
    const dy = Math.abs(touch.clientY - drag.y)
    if (drag.sideways || (dx > 2 && dx > dy)) event.preventDefault()
  }

  // px/ms over the drag's last moves, + to the right; 0 when the finger
  // stopped before letting go.
  #velocity(drag, event) {
    const first = drag.samples[0]
    const last = drag.samples[drag.samples.length - 1]
    if (event.timeStamp - last.t > FLICK_WINDOW || last.t <= first.t) return 0
    return (last.x - first.x) / (last.t - first.t)
  }

  #open(offset) {
    this.#offset = offset
    this.#paint(offset, true)
    this.dispatch("opened", { detail: { element: this.element } })

    // A tap anywhere else closes it; an action's own tap still goes through.
    this.#outside?.abort()
    this.#outside = new AbortController()
    document.addEventListener("pointerdown", (event) => {
      if (!this.element.contains(event.target)) this.close()
    }, { signal: this.#outside.signal, capture: true })
  }

  #runFull() {
    const action = this.#fullAction
    this.#paint(this.element.offsetWidth, true)
    clearTimeout(this.#full)
    this.#full = setTimeout(() => {
      action?.click()
      this.close()
    }, this.#still ? 0 : 180)
  }

  // Past a side's actions the content moves less and less: iOS's rubber
  // band, (1 - 1 / (x * 0.55 / d + 1)) * d. A side without actions only
  // gives that resistance.
  #resist(offset) {
    const side = offset >= 0 ? "leading" : "trailing"
    const limit = this.#width(side) + (side === "leading" && this.#fullAction ? FULL : 0)
    const beyond = Math.abs(offset) - limit
    if (beyond <= 0) return offset

    const d = this.element.offsetWidth
    return Math.sign(offset) * (limit + (1 - 1 / (beyond * 0.55 / d + 1)) * d)
  }

  #armedAt(offset) {
    if (offset > 0 && this.#fullAction && offset >= this.#width("leading") + FULL) return "full"
    if (offset > 0 && this.#width("leading") && offset >= this.#width("leading") / 2) return "leading"
    if (offset < 0 && this.#width("trailing") && -offset >= this.#width("trailing") / 2) return "trailing"
    return null
  }

  // The width a side's actions take when open: each one's minimum width
  // (bridgekit.css's --bridgekit-swipe-action-width), measured so text
  // scaling keeps it true.
  #width(side) {
    const layer = side === "leading" ? (this.hasLeadingTarget && this.leadingTarget) : (this.hasTrailingTarget && this.trailingTarget)
    if (!layer) return 0

    return [ ...layer.querySelectorAll("[data-bridgekit--swipe-target~=action]") ]
      .reduce((sum, action) => sum + (parseFloat(getComputedStyle(action).minWidth) || 0), 0)
  }

  get #fullAction() {
    return this.hasLeadingTarget ? this.leadingTarget.querySelector("[data-full]") : null
  }

  #fullOn(on) {
    const action = this.#fullAction
    if (action) action.style.flexGrow = on ? "100" : ""
  }

  #paint(offset, animate) {
    const ease = animate && !this.#still ? "transform 320ms cubic-bezier(.25, 1.1, .4, 1), width 320ms cubic-bezier(.25, 1.1, .4, 1)" : "none"
    this.surfaceTarget.style.transition = ease
    this.surfaceTarget.style.transform = offset ? `translateX(${offset}px)` : ""
    for (const [ layer, width ] of [ [ this.hasLeadingTarget && this.leadingTarget, Math.max(offset, 0) ],
                                     [ this.hasTrailingTarget && this.trailingTarget, Math.max(-offset, 0) ] ]) {
      if (!layer) continue
      layer.style.transition = ease
      layer.style.width = `${width}px`
      layer.inert = width === 0
    }
  }

  get #still() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }
}

