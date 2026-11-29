// node --test test/javascript/ — the contact-picker controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { fillFields, requestedFields } from "../../app/javascript/bridgekit/helpers/contacts.js"

class FakeInput {
  constructor(value = "") { this.value = value; this.events = [] }
  dispatchEvent(event) { this.events.push([event.type, event.bubbles]) }
}
const scopeOf = inputs => ({ querySelector: selector => inputs[selector] ?? null })

test("asks only for the known fields the page maps, in a fixed order", () => {
  assert.deepEqual(requestedFields({ email: "#e", phone: "#p", birthday: "#b" }), ["phone", "email"])
})

test("writes each picked value and fires bubbling input and change", () => {
  const phone = new FakeInput()
  const name = new FakeInput()
  const written = fillFields({ name: "#name", phone: "#phone" }, { name: "Rita Pérez", phone: "+34 600 12 34 56" },
                             { scope: scopeOf({ "#name": name, "#phone": phone }) })

  assert.equal(name.value, "Rita Pérez")
  assert.equal(phone.value, "+34 600 12 34 56")
  assert.deepEqual(phone.events, [["input", true], ["change", true]])
  assert.equal(written.length, 2)
})

test("leaves a field alone when the contact has nothing for it", () => {
  const email = new FakeInput("rita@example.com")
  fillFields({ email: "#email" }, { name: "Rita" }, { scope: scopeOf({ "#email": email }) })

  assert.equal(email.value, "rita@example.com")
  assert.deepEqual(email.events, [])
})

test("looks in the form first, then the whole page", () => {
  const outside = new FakeInput()
  fillFields({ phone: "#phone" }, { phone: "600" }, { scope: scopeOf({}), root: scopeOf({ "#phone": outside }) })

  assert.equal(outside.value, "600")
})

test("a bad selector is skipped, and the other fields still fill", () => {
  const phone = new FakeInput()
  const scope = { querySelector: selector => { if (selector === "#!") throw new SyntaxError("bad"); return phone } }
  const error = console.error
  console.error = () => {}
  fillFields({ name: "#!", phone: "#phone" }, { name: "Rita", phone: "600" }, { scope })
  console.error = error

  assert.equal(phone.value, "600")
})

test("skips selectors that match nothing, and a missing form", () => {
  assert.deepEqual(fillFields({ phone: "#nope" }, { phone: "600" }, { scope: null, root: scopeOf({}) }), [])
})
