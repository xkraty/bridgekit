// node --test test/javascript/ — the location controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { locationReply } from "../../app/javascript/bridgekit/helpers/location.js"

test("a position is written for the form", () => {
  assert.deepEqual(locationReply({ status: "located", latitude: 28.1235459, longitude: -15.4362574, accuracy: 12.7 }),
                   { status: "located", latitude: "28.123546", longitude: "-15.436257", accuracy: "13" })
})

test("an accuracy is optional", () => {
  assert.equal("accuracy" in locationReply({ status: "located", latitude: 1, longitude: 2, accuracy: -1 }), false)
})

test("coordinates out of range, or missing, are unavailable", () => {
  assert.deepEqual(locationReply({ status: "located", latitude: 91, longitude: 0 }), { status: "unavailable" })
  assert.deepEqual(locationReply({ status: "located", latitude: "x", longitude: 0 }), { status: "unavailable" })
  assert.deepEqual(locationReply({ status: "located" }), { status: "unavailable" })
})

test("anything else carries its status only", () => {
  assert.deepEqual(locationReply({ status: "denied", latitude: 1 }), { status: "denied" })
  assert.deepEqual(locationReply(undefined), { status: "unavailable" })
})
