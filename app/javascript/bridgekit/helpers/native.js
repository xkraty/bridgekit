// Pure helpers for the payloads of toast, haptic, menu, nav-button and fab
// (see docs/components/). No imports, so test/javascript runs them under
// plain Node.

export const HAPTICS = ["success", "warning", "error", "selection", "light", "medium", "heavy"]

// A known haptic type, or "success" for anything else.
export function hapticType(type) {
  return HAPTICS.includes(type) ? type : "success"
}

// What "show" of a toast sends: the message value, else the element's text.
export function toastPayload({ message, style, duration }, text = "") {
  return {
    message: message || text.trim(),
    style: style === "error" ? "error" : "default",
    duration: Math.min(Math.max(Number(duration) || 4, 1), 10)
  }
}

// The anchor's box in CSS px, relative to the viewport, plus the page's
// scroll: iOS places the menu in the scrolled content, Android over the
// visible web view.
export function anchorPayload(element, view = globalThis) {
  const { x, y, width, height } = element.getBoundingClientRect()
  return { rect: { x, y, width, height }, scroll: { x: view.scrollX || 0, y: view.scrollY || 0 } }
}

// Whether a button's element, or the element a click: button clicks, is
// disabled: the native button greys out with it.
export function isEnabled(element, target = null) {
  return ![ element, target ].some(node => node && (node.disabled === true ||
    node.hasAttribute?.("disabled") || node.getAttribute?.("aria-disabled") === "true"))
}

// Tells a long press from a tap: start() on pointerdown, move() on
// pointermove, cancel() on pointerup or pointercancel. `onPress` runs after
// `delay` ms without lifting or moving more than `slop` px; consumed() is then
// true once, to swallow the click that may follow.
export function longPress(onPress, { delay = 500, slop = 10, timers = globalThis } = {}) {
  let timer = null
  let origin = null
  let pressed = false

  return {
    start(x, y) {
      this.cancel()
      origin = { x, y }
      timer = timers.setTimeout(() => {
        timer = null
        pressed = true
        onPress()
      }, delay)
    },
    move(x, y) {
      if (origin && Math.hypot(x - origin.x, y - origin.y) > slop) this.cancel()
    },
    cancel() {
      if (timer) timers.clearTimeout(timer)
      timer = null
      origin = null
    },
    consumed() {
      const was = pressed
      pressed = false
      return was
    }
  }
}
