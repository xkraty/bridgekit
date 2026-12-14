// node --test test/javascript/ — where a released swipe row settles.
import { test } from "node:test"
import assert from "node:assert/strict"
import { settle } from "../../app/javascript/bridgekit/helpers/swipe.js"

test("a slow release keeps the side more than half open", () => {
  assert.equal(settle(-80, 0, 72, 144), "trailing")
  assert.equal(settle(-60, 0, 72, 144), null)
  assert.equal(settle(40, 0, 72, 144), "leading")
  assert.equal(settle(30, 0, 72, 144), null)
})

test("a flick opens the side it moves towards, however short", () => {
  assert.equal(settle(-30, -0.8, 72, 144), "trailing")
  assert.equal(settle(20, 0.6, 72, 144), "leading")
})

test("a flick back shuts an open row", () => {
  assert.equal(settle(-120, 0.7, 72, 144), null)
  assert.equal(settle(60, -0.7, 72, 144), null)
})

test("a flick towards a side without actions shuts", () => {
  assert.equal(settle(20, 0.9, 0, 144), null)
  assert.equal(settle(-20, -0.9, 72, 0), null)
})
