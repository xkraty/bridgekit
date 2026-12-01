// node --test test/javascript/ — the payload helpers of toast, haptic, menu,
// nav-button, fab, tab-action, toolbar and search, and the once-per-element rule.
import { test } from "node:test"
import assert from "node:assert/strict"
import { HAPTICS, TITLE_CONTROLS, anchorPayload, hapticType, isEnabled, logoPayload, longPress, searchURL, tabActionPayload, titleTaken, toastPayload, toolbarPayload } from "../../app/javascript/bridgekit/helpers/native.js"
import { once } from "../../app/javascript/bridgekit/helpers/once.js"

class FakeElement {
  constructor(attributes = {}) { this.attributes = { ...attributes } }
  getAttribute(name) { return this.attributes[name] ?? null }
  setAttribute(name, value) { this.attributes[name] = String(value) }
  hasAttribute(name) { return name in this.attributes }
}
const page = (attributes = {}) => ({ documentElement: new FakeElement(attributes) })

test("once runs a name the first time only, and marks the element", () => {
  const element = new FakeElement()

  assert.equal(once(element, "toast", page()), true)
  assert.equal(once(element, "toast", page()), false)
  assert.equal(once(element, "haptic", page()), true)
  assert.equal(element.getAttribute("data-bridgekit-done"), "toast haptic")
})

test("once never runs on Turbo's cache preview", () => {
  const element = new FakeElement()

  assert.equal(once(element, "toast", page({ "data-turbo-preview": "" })), false)
  assert.equal(element.hasAttribute("data-bridgekit-done"), false)
})

test("a toast sends the message value, else the element's text", () => {
  assert.deepEqual(toastPayload({ message: "Saved", style: "", duration: 0 }), { message: "Saved", style: "default", duration: 4 })
  assert.equal(toastPayload({ message: "" }, "  Booking moved \n").message, "Booking moved")
})

test("a toast's style is default or error, and its duration 1–10 s", () => {
  assert.equal(toastPayload({ message: "x", style: "error" }).style, "error")
  assert.equal(toastPayload({ message: "x", style: "loud" }).style, "default")
  assert.equal(toastPayload({ message: "x", duration: 30 }).duration, 10)
  assert.equal(toastPayload({ message: "x", duration: 0.5 }).duration, 1)
})

test("a haptic type is a known one, else success", () => {
  for (const type of HAPTICS) assert.equal(hapticType(type), type)
  assert.equal(hapticType("rumble"), "success")
  assert.equal(hapticType(undefined), "success")
})

test("the anchor's box is relative to the viewport, with the page's scroll", () => {
  const anchor = { getBoundingClientRect: () => ({ x: 16, y: 120.5, width: 44, height: 44, top: 120.5 }) }

  assert.deepEqual(anchorPayload(anchor, { scrollX: 0, scrollY: 300 }),
                   { rect: { x: 16, y: 120.5, width: 44, height: 44 }, scroll: { x: 0, y: 300 } })
})

test("a button is disabled with its element or its click: target", () => {
  assert.equal(isEnabled(new FakeElement()), true)
  assert.equal(isEnabled(new FakeElement({ disabled: "" })), false)
  assert.equal(isEnabled(new FakeElement({ "aria-disabled": "true" })), false)
  assert.equal(isEnabled(new FakeElement({ "aria-disabled": "false" })), true)
  assert.equal(isEnabled(new FakeElement(), { disabled: true }), false)
  assert.equal(isEnabled(new FakeElement(), null), true)
})

const fakeTimers = () => {
  const timers = { pending: new Map(), next: 1 }
  timers.setTimeout = (callback, delay) => { const id = timers.next++; timers.pending.set(id, { callback, delay }); return id }
  timers.clearTimeout = id => timers.pending.delete(id)
  timers.fire = () => { for (const [id, { callback }] of timers.pending) { timers.pending.delete(id); callback() } }
  return timers
}

test("a long press fires after the delay and swallows the click that follows", () => {
  const timers = fakeTimers()
  let pressed = 0
  const press = longPress(() => pressed++, { timers })

  press.start(10, 10)
  assert.equal(timers.pending.values().next().value.delay, 500)
  timers.fire()

  assert.equal(pressed, 1)
  assert.equal(press.consumed(), true)
  assert.equal(press.consumed(), false)
})

test("lifting early or moving is a tap or a scroll, not a press", () => {
  const timers = fakeTimers()
  let pressed = 0
  const press = longPress(() => pressed++, { timers })

  press.start(10, 10)
  press.cancel()
  timers.fire()
  press.start(10, 10)
  press.move(13, 14)
  assert.equal(timers.pending.size, 1)
  press.move(10, 40)
  timers.fire()

  assert.equal(pressed, 0)
  assert.equal(press.consumed(), false)
})

test("a long press that no click follows doesn't swallow the next tap", () => {
  const timers = fakeTimers()
  const press = longPress(() => {}, { timers })

  press.start(10, 10)
  timers.fire()
  press.cancel()
  // The next press is a tap: lifted before the delay.
  press.start(10, 10)
  press.cancel()

  assert.equal(press.consumed(), false)
})

test("a long press stops swallowing a click after a moment", () => {
  const timers = fakeTimers()
  let clock = 0
  const press = longPress(() => {}, { timers, swallow: 800, now: () => clock })

  press.start(10, 10)
  timers.fire()
  clock = 2000

  assert.equal(press.consumed(), false)
})

test("a logo sends absolute URLs, dark falling back to light", () => {
  assert.deepEqual(logoPayload({ light: "/assets/logo-1a2b.png", dark: "", label: "" }, "https://example.test/agenda"),
                   { light: "https://example.test/assets/logo-1a2b.png", dark: "https://example.test/assets/logo-1a2b.png" })
  assert.deepEqual(logoPayload({ light: "https://cdn.test/l.png", dark: "https://cdn.test/d.png", label: "Example" }, "https://example.test/"),
                   { light: "https://cdn.test/l.png", dark: "https://cdn.test/d.png", label: "Example" })
})

test("a title-menu or segments on the page takes the title from the logo", () => {
  const page = selector => ({ querySelector: query => (query === TITLE_CONTROLS && selector) ? {} : null })

  assert.equal(titleTaken(page(true)), true)
  assert.equal(titleTaken(page(false)), false)
  assert.match(TITLE_CONTROLS, /bridgekit--title-menu/)
  assert.match(TITLE_CONTROLS, /bridgekit--segments/)
})

const tool = (title, placement, extra = {}) => ({ item: { title, selected: false, ...extra }, placement, enabled: true })

test("toolbarPayload keeps three bar items, one primary and every more item", () => {
  const { shown, data } = toolbarPayload([
    tool("A", "bar"), tool("B", "bar"), tool("C", "bar"), tool("D", "bar"),
    tool("P", "primary"), tool("Q", "primary"),
    tool("X", "more"), tool("Y", "more"), tool("Z", "more")
  ], "Más")

  assert.deepEqual(shown, [0, 1, 2, 4, 6, 7, 8])
  assert.equal(data.more, "Más")
  assert.deepEqual(data.items.map(item => item.title), ["A", "B", "C", "P", "X", "Y", "Z"])
})

test("toolbarPayload sends destructive on more items only, and drops selected", () => {
  const { data } = toolbarPayload([
    tool("Call", "bar", { iosIcon: "phone", destructive: true }),
    tool("Cancel", "more", { destructive: true })
  ])

  assert.deepEqual(data.items, [
    { title: "Call", iosIcon: "phone", placement: "bar", enabled: true },
    { title: "Cancel", placement: "more", enabled: true, destructive: true }
  ])
  assert.equal(data.more, "More")
})

test("toolbarPayload sends label on the buttons that ask for it, never on more items", () => {
  const { data } = toolbarPayload([
    { ...tool("Call", "bar"), label: false },
    { ...tool("Move", "primary"), label: true },
    { ...tool("Cancel", "more"), label: true }
  ])

  assert.deepEqual(data.items.map(item => item.label), [undefined, true, undefined])
})

test("toolbarPayload reads an unknown placement as bar", () => {
  const { data } = toolbarPayload([tool("A", undefined), tool("B", "side")])

  assert.deepEqual(data.items.map(item => item.placement), ["bar", "bar"])
})

test("tabActionPayload sends the look, the icons and the link's url", () => {
  const payload = tabActionPayload({ bridgeIosTint: "brand", bridgeIosIconSize: "30" },
    { title: "Assistant", iosIcon: "mark", androidIcon: "mark", selected: false }, "https://example.test/assistant")

  assert.deepEqual(payload, { title: "Assistant", iosIcon: "mark", androidIcon: "mark", iosTint: "brand", iosIconSize: 30, url: "https://example.test/assistant" })
})

test("tabActionPayload leaves out what isn't set, a size that isn't a number, and a button's missing url", () => {
  assert.deepEqual(tabActionPayload({ bridgeIosIconSize: "big" }, { title: "Compose" }, undefined), { title: "Compose" })
})

test("search's url is the form's action with the fields as its query", () => {
  assert.equal(searchURL("https://example.test/people", [["q", "ana maría"], ["sort", "name"]]),
               "https://example.test/people?q=ana+mar%C3%ADa&sort=name")
  assert.equal(searchURL("https://example.test/people?q=old", [["q", ""]]), "https://example.test/people?q=")
})

test("search's url leaves files out", () => {
  assert.equal(searchURL("https://example.test/people", [["q", "ana"], ["photo", { name: "a.png" }]]),
               "https://example.test/people?q=ana")
})
