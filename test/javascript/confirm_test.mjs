// node --test test/javascript/ — the Turbo confirm hook behind "confirm".
import { test } from "node:test"
import assert from "node:assert/strict"
import { confirmMethod, confirmPayload, installConfirm, resetConfirm } from "../../app/javascript/bridgekit/confirm.js"

const element = (attributes = {}) => ({
  getAttribute: name => (name in attributes ? attributes[name] : null),
  hasAttribute: name => name in attributes
})
const page = (metas = {}) => ({
  querySelector: selector => {
    const name = selector.match(/name="(.+)"/)?.[1]
    return name in metas ? element({ content: metas[name] }) : null
  },
  listeners: [],
  addEventListener(type, listener, capture) { this.listeners.push({ type, listener, capture }) }
})
const fakeBridge = (supported, answer) => ({
  sent: [],
  supportsComponent: name => supported.includes(name),
  send(message) { this.sent.push(message); queueMicrotask(() => message.callback({ data: answer })); return "1" }
})

test("the title is the confirm text; labels nobody set are left out", () => {
  assert.deepEqual(confirmPayload("Delete Rita?", [element()], page()), { title: "Delete Rita?", destructive: false })
})

test("reads the options from the first element that has each, then the page's defaults", () => {
  const submitter = element({ "data-turbo-confirm-button": "Delete", "data-turbo-confirm-destructive": "true" })
  const form = element({ "data-turbo-confirm-description": "This can't be undone.", "data-turbo-confirm-button": "Okay" })

  assert.deepEqual(
    confirmPayload("Delete?", [submitter, form], page({ "bridgekit:confirm-button": "OK", "bridgekit:confirm-cancel": "Cancel" })),
    { title: "Delete?", destructive: true, description: "This can't be undone.", confirm: "Delete", cancel: "Cancel" }
  )
})

test("destructive accepts the bare attribute and refuses false", () => {
  assert.equal(confirmPayload("x", [element({ "data-turbo-confirm-destructive": "" })], page()).destructive, true)
  assert.equal(confirmPayload("x", [element({ "data-turbo-confirm-destructive": "false" })], page()).destructive, false)
})

test("in a shell with the component the native answer resolves the promise", async () => {
  const bridge = fakeBridge(["confirm"], { confirmed: true })
  const method = confirmMethod({ fallback: () => assert.fail("used the fallback"), root: page(), bridge: () => bridge })

  assert.equal(await method("Are you sure?", element(), null), true)
  assert.equal(bridge.sent[0].component, "confirm")
  assert.equal(bridge.sent[0].event, "show")
  assert.equal(bridge.sent[0].data.title, "Are you sure?")
})

test("a cancel, or a reply without an answer, is a no", async () => {
  for (const answer of [{ confirmed: false }, {}]) {
    const method = confirmMethod({ fallback: () => true, root: page(), bridge: () => fakeBridge(["confirm"], answer) })
    assert.equal(await method("Are you sure?", element(), null), false)
  }
})

test("browsers and shells without the component keep the hook Turbo had", async () => {
  const calls = []
  const fallback = (...args) => { calls.push(args); return Promise.resolve(true) }

  for (const bridge of [() => undefined, () => fakeBridge(["title-menu"], {})]) {
    assert.equal(await confirmMethod({ fallback, root: page(), bridge })("Are you sure?", "form", "submitter"), true)
  }
  assert.deepEqual(calls, [["Are you sure?", "form", "submitter"], ["Are you sure?", "form", "submitter"]])
})

test("takes over Turbo.config.forms.confirm once, keeping the app's own as the fallback", () => {
  resetConfirm()
  const own = () => Promise.resolve(true)
  const turbo = { config: { forms: { confirm: own } } }
  const root = page()

  assert.equal(installConfirm({ turbo, root }), true)
  assert.notEqual(turbo.config.forms.confirm, own)
  assert.equal(installConfirm({ turbo, root }), false)
  assert.equal(root.listeners[0].type, "click")
  assert.equal(root.listeners[0].capture, true)
})

test("falls back to setConfirmMethod on a Turbo without config", () => {
  resetConfirm()
  let set = null
  installConfirm({ turbo: { setConfirmMethod: method => { set = method } }, root: page() })

  assert.equal(typeof set, "function")
})

test("a data-turbo-method link's options reach the dialog through the hidden form Turbo makes", async () => {
  resetConfirm()
  const turbo = { config: { forms: {} } }
  const root = page()
  installConfirm({ turbo, root })
  const link = element({ "data-turbo-confirm": "Cancel the appointment?", "data-turbo-confirm-destructive": "true" })
  root.listeners[0].listener({ target: { closest: () => link } })

  const bridge = fakeBridge(["confirm"], { confirmed: true })
  globalThis.HotwireNative = { web: bridge }
  const form = element({ hidden: "", "data-turbo": "true", "data-turbo-confirm": "Cancel the appointment?" })
  await turbo.config.forms.confirm("Cancel the appointment?", form, null)
  delete globalThis.HotwireNative

  assert.equal(bridge.sent[0].data.destructive, true)
})
