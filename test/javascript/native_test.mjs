// node --test test/javascript/ — the payload helpers of toast, haptic, menu,
// nav-button and fab, and the once-per-element rule.
import { test } from "node:test"
import assert from "node:assert/strict"
import { HAPTICS, anchorPayload, hapticType, isEnabled, longPress, toastPayload } from "../../app/javascript/bridgekit/helpers/native.js"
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
