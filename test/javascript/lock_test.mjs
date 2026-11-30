// node --test test/javascript/ — the payloads of "lock".
import { test } from "node:test"
import assert from "node:assert/strict"
import { LOCK_KINDS, lockPayload, lockReply } from "../../app/javascript/bridgekit/helpers/lock.js"

test("lockPayload sends the strings that are set and whole seconds within an hour", () => {
  assert.deepEqual(lockPayload({ title: " Unlock Example ", button: "Unlock", after: 90.4 }),
                   { title: "Unlock Example", button: "Unlock", after: 90 })
  assert.deepEqual(lockPayload({ after: 7200 }), { after: 3600 })
  assert.deepEqual(lockPayload({ after: -1 }), { after: 0 })
  assert.deepEqual(lockPayload({ after: 0 }), { after: 0 })
})

test("lockPayload leaves out blanks, so the native side keeps what it has", () => {
  assert.deepEqual(lockPayload({ title: "  ", button: "", after: "" }), {})
  assert.deepEqual(lockPayload({ after: "soon" }), {})
  assert.deepEqual(lockPayload(), {})
})

test("lockReply reads the reply defensively", () => {
  assert.deepEqual(lockReply({ available: true, kind: "faceID", enabled: true, after: 60 }),
                   { available: true, kind: "faceID", enabled: true })
  assert.deepEqual(lockReply({ available: true, kind: "retina", enabled: false }),
                   { available: true, kind: "none", enabled: false })
  assert.deepEqual(lockReply({ available: false, kind: "none", enabled: true }),
                   { available: false, kind: "none", enabled: false })
  assert.deepEqual(lockReply(undefined), { available: false, kind: "none", enabled: false })
})

test("every kind the native halves report is known", () => {
  assert.deepEqual(LOCK_KINDS, ["faceID", "touchID", "opticID", "fingerprint", "face", "biometrics", "passcode", "none"])
})
