// node --test test/javascript/ — which drags turn a pager's page.
import { test } from "node:test"
import assert from "node:assert/strict"
import { isPlainClick, mayTurn, touchPayload } from "../../app/javascript/bridgekit/helpers/pager.js"

// Just enough of an element: a parent chain, a box, and a class to ignore.
function element({ parent = null, ignored = false, scrollWidth = 100, overflowX = "visible", top = 0 } = {}) {
  return {
    parentElement: parent, scrollWidth, clientWidth: 100, overflowX,
    contains(other) {
      for (let node = other; node; node = node.parentElement) if (node === this) return true
      return false
    },
    closest() {
      for (let node = this; node; node = node.parentElement) if (node.ignored) return node
      return null
    },
    getBoundingClientRect: () => ({ top }),
    ignored
  }
}
const styleOf = ({ overflowX }) => ({ overflowX })
const body = element()
const page = element({ parent: body, top: 80 })

test("a drag inside the pager turns it", () => {
  assert.equal(mayTurn(element({ parent: element({ parent: page }) }), page, 100, styleOf), true)
  assert.equal(mayTurn(page, page, 100, styleOf), true)
})

test("a drag on the bare page turns it only below the pager's top", () => {
  assert.equal(mayTurn(body, page, 600, styleOf), true)
  assert.equal(mayTurn(body, page, 40, styleOf), false)
})

test("a drag on something beside the pager doesn't", () => {
  assert.equal(mayTurn(element({ parent: body }), page, 600, styleOf), false)
})

test("a drag on what is dragged itself doesn't", () => {
  const slider = element({ parent: page, ignored: true })
  assert.equal(mayTurn(element({ parent: slider }), page, 100, styleOf), false)
})

test("a drag on what scrolls sideways doesn't; on what is only clipped it does", () => {
  const strip = element({ parent: page, scrollWidth: 400, overflowX: "auto" })
  assert.equal(mayTurn(element({ parent: strip }), page, 100, styleOf), false)
  const clipped = element({ parent: page, scrollWidth: 400, overflowX: "hidden" })
  assert.equal(mayTurn(element({ parent: clipped }), page, 100, styleOf), true)
})

test("touchPayload measures the pager from the top of the document", () => {
  const view = { scrollY: 200, getComputedStyle: styleOf, getSelection: () => ({ isCollapsed: true }) }
  const one = { target: page, touches: [ { clientY: 100 } ] }
  assert.deepEqual(touchPayload(one, page, view), { turns: true, top: 280 })
  assert.equal(touchPayload({ ...one, touches: [ ...one.touches, { clientY: 1 } ] }, page, view).turns, false)
  assert.equal(touchPayload(one, page, { ...view, getSelection: () => ({ isCollapsed: false }) }).turns, false)
})

test("a click for a new tab stays the browser's", () => {
  assert.equal(isPlainClick({ button: 0 }), true)
  assert.equal(isPlainClick({ button: 0, metaKey: true }), false)
  assert.equal(isPlainClick({ button: 1 }), false)
})
