// node --test test/javascript/ — section-index's finger-to-entry math.
import { test } from "node:test"
import assert from "node:assert/strict"
import { entryAt, nearestLive } from "../../app/javascript/bridgekit/helpers/section_index.js"

test("entryAt spreads the entries evenly over the strip", () => {
  assert.equal(entryAt(0, 0, 270, 27), 0)
  assert.equal(entryAt(9.9, 0, 270, 27), 0)
  assert.equal(entryAt(10, 0, 270, 27), 1)
  assert.equal(entryAt(135, 0, 270, 27), 13)
  assert.equal(entryAt(269, 0, 270, 27), 26)
})

test("entryAt keeps the first or last entry when the finger leaves the strip", () => {
  assert.equal(entryAt(-40, 100, 370, 27), 0)
  assert.equal(entryAt(900, 100, 370, 27), 26)
})

test("entryAt has nothing without entries, and one entry for a strip with no height", () => {
  assert.equal(entryAt(10, 0, 100, 0), null)
  assert.equal(entryAt(10, 50, 50, 3), 0)
})

test("nearestLive lands on the entry itself, else the closest before, else after", () => {
  const live = [ false, true, false, false, true, false ]

  assert.equal(nearestLive(1, live), 1)
  assert.equal(nearestLive(3, live), 1)
  assert.equal(nearestLive(5, live), 4)
  assert.equal(nearestLive(0, live), 1)
})

test("nearestLive has nothing when no entry is live or no index is given", () => {
  assert.equal(nearestLive(2, [ false, false, false ]), null)
  assert.equal(nearestLive(null, [ true ]), null)
})
