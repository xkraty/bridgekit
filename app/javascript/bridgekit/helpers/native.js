// Pure helpers for the payloads of toast, haptic, menu, nav-button, fab, tab-action, logo and search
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
// true once, within `swallow` ms, to swallow the click that may follow. No
// click follows on most phones (the native menu takes the touch), so the
// next press, or the time running out, forgets it.
export function longPress(onPress, { delay = 500, slop = 10, swallow = 800, timers = globalThis, now = () => Date.now() } = {}) {
  let timer = null
  let origin = null
  let pressedAt = null

  return {
    start(x, y) {
      this.cancel()
      pressedAt = null
      origin = { x, y }
      timer = timers.setTimeout(() => {
        timer = null
        pressedAt = now()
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
      const was = pressedAt !== null && now() - pressedAt <= swallow
      pressedAt = null
      return was
    }
  }
}

// The title controls a logo gives way to.
export const TITLE_CONTROLS = '[data-controller~="bridgekit--title-menu"], [data-controller~="bridgekit--segments"]'

// Whether a title-menu or segments has the title on this page.
export function titleTaken(root) {
  return Boolean(root?.querySelector?.(TITLE_CONTROLS))
}

// The toolbar's places: the shared group, the button apart at the trailing
// end, and the "⋯" menu.
export const TOOLBAR_PLACEMENTS = ["bar", "primary", "more"]
export const TOOLBAR_LIMIT = 3

// What toolbar's "connect" sends, from each item's payload (itemPayload),
// placement and enabled state: up to three bar buttons and one primary, and
// every more item; the rest are dropped. `shown` holds the indexes of the
// items kept, so a reply's index finds its element. A button with `label`
// shows its title (beside its icon on Android, instead of it on iOS).
export function toolbarPayload(items, more) {
  const counts = { bar: 0, primary: 0 }
  const limits = { bar: TOOLBAR_LIMIT, primary: 1 }
  const shown = []
  const payload = []
  items.forEach(({ item, placement, enabled, label }, index) => {
    const place = TOOLBAR_PLACEMENTS.includes(placement) ? placement : "bar"
    if (place !== "more" && ++counts[place] > limits[place]) return
    const { selected, destructive, ...rest } = item
    shown.push(index)
    payload.push({ ...rest, placement: place, enabled,
      ...(place === "more" && destructive ? { destructive: true } : {}),
      ...(place !== "more" && label ? { label: true } : {}) })
  })
  return { shown, data: { more: more || "More", items: payload } }
}

// What logo's "connect" sends: absolute URLs, dark falling back to light.
export function logoPayload({ light, dark, label }, base) {
  const absolute = url => new URL(url, base).href
  const payload = { light: absolute(light), dark: absolute(dark || light) }
  if (label) payload.label = label
  return payload
}

// tab-action's "connect": the item's title and icons, the wrapper's iOS look
// (ios_tint:, ios_icon_size:) and the link's url, absolute. `item` is the
// result of itemPayload, `href` the link's (undefined for a button).
export function tabActionPayload(wrapperDataset, { title, iosIcon, androidIcon }, href) {
  const payload = { title }
  if (iosIcon) payload.iosIcon = iosIcon
  if (androidIcon) payload.androidIcon = androidIcon
  if (wrapperDataset.bridgeIosTint) payload.iosTint = wrapperDataset.bridgeIosTint
  const size = Number(wrapperDataset.bridgeIosIconSize)
  if (size > 0) payload.iosIconSize = size
  if (href) payload.url = href
  return payload
}

// Where search's GET form goes with its current fields: the form's action
// with the fields as its query, in place of any it had. Files are left out.
export function searchURL(action, entries) {
  const url = new URL(action)
  url.search = new URLSearchParams([ ...entries ].filter(([, value]) => typeof value === "string")).toString()
  return url.href
}
