// node --test test/javascript/ — which drags turn a pager's page.
import { test } from "node:test"
import assert from "node:assert/strict"
import { askedElsewhere, isInUse, isOld, isPlainClick, loadedAt, mayPull, mayTurn, pagerSource, rowShown, scrollToRow, touchPayload, visibleTop } from "../../app/javascript/bridgekit/helpers/pager.js"

// Just enough of an element: a parent chain, a box, and a class to ignore.
function element({ parent = null, ignored = false, scrollWidth = 100, overflowX = "visible", scrollHeight = 100, overflowY = "visible", top = 0, bottom = top, rows = [] } = {}) {
  return {
    parentElement: parent, scrollWidth, clientWidth: 100, overflowX, scrollHeight, clientHeight: 100, overflowY,
    contains(other) {
      for (let node = other; node; node = node.parentElement) if (node === this) return true
      return false
    },
    closest() {
      for (let node = this; node; node = node.parentElement) if (node.ignored) return node
      return null
    },
    getBoundingClientRect: () => ({ top, bottom, left: 0, width: 100 }),
    querySelectorAll: () => rows,
    ignored
  }
}
const styleOf = ({ overflowX, overflowY }) => ({ overflowX, overflowY })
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

test("a pull is the page's, unless something inside scrolls or keeps the finger", () => {
  const row = element({ parent: page })
  assert.equal(mayPull(row, styleOf), true)
  assert.equal(mayPull(element({ parent: element({ parent: page, ignored: true }) }), styleOf), false)
  const list = element({ parent: element({ parent: page }), scrollHeight: 400, overflowY: "auto" })
  assert.equal(mayPull(element({ parent: list }), styleOf), false)
})

test("touchPayload measures the pager from the top of the document", () => {
  const view = { scrollY: 200, document: { elementFromPoint: () => page }, getComputedStyle: styleOf, getSelection: () => ({ isCollapsed: true }) }
  const one = { target: page, touches: [ { clientY: 100 } ] }
  assert.deepEqual(touchPayload(one, page, view), { turns: true, pulls: true, top: 280, visible: 80, at: null })
  assert.equal(touchPayload({ ...one, touches: [ ...one.touches, { clientY: 1 } ] }, page, view).turns, false)
  assert.equal(touchPayload(one, page, { ...view, getSelection: () => ({ isCollapsed: false }) }).turns, false)
})

test("the pager shows from under a sticky header", () => {
  const scrolled = element({ parent: body, top: -300 })
  const header = element({ parent: body, bottom: 90 })
  const button = element({ parent: header, bottom: 60 })
  assert.equal(visibleTop(scrolled, { elementFromPoint: (x, y) => y < 90 ? button : scrolled }), 90)
  assert.equal(visibleTop(scrolled, { elementFromPoint: () => scrolled }), 0)
  assert.equal(visibleTop(page, { elementFromPoint: () => null }), 80)
})

test("the next page opens at the same row", () => {
  const row = (at, top) => ({ ...element({ top, bottom: top + 50 }), dataset: { bridgekitPagerAt: String(at) } })
  const day = element({ rows: [ row(540, 20), row(600, 70), row(660, 120) ] })
  assert.deepEqual(rowShown(day, 90), { value: 600, y: 90, past: 20 })
  const next = element({ rows: [ row(480, 300), row(570, 500), row(690, 900) ] })
  assert.equal(scrollToRow(next, { value: 600, y: 90, past: 20 }, 0), 430)
  assert.equal(scrollToRow(next, { value: 600, y: 90, past: 200 }, 0), 451, "a shorter row keeps its end in view")
  assert.equal(scrollToRow(next, { value: 60, y: 90, past: 20 }, 0), 230)
  assert.equal(rowShown(element(), 0), null)
  assert.equal(scrollToRow(element(), { value: 1, y: 0 }, 0), null)
})

test("a click for a new tab stays the browser's", () => {
  assert.equal(isPlainClick({ button: 0 }), true)
  assert.equal(isPlainClick({ button: 0, metaKey: true }), false)
  assert.equal(isPlainClick({ button: 1 }), false)
})

test("a page asked for elsewhere is taken once, unless it was long ago", () => {
  const items = new Map([ [ "bridgekit-pager:asked", "1000 https://e.test/a b" ] ])
  const storage = { getItem: key => items.get(key) ?? null, removeItem: key => items.delete(key) }
  assert.equal(askedElsewhere(storage, 2000), "https://e.test/a b")
  assert.equal(askedElsewhere(storage, 2000), null)
  items.set("bridgekit-pager:asked", "1000 https://e.test/a")
  assert.equal(askedElsewhere(storage, 100_000), null)
  assert.equal(items.size, 0)
})

test("a page loaded ahead gives the pager's frame as it came, or nothing without one", () => {
  const pager = { closest: name => name === "turbo-frame" ? { outerHTML: "<turbo-frame>…</turbo-frame>" } : null }
  const html = pagerSource({ querySelector: () => pager }, 1000)
  assert.equal(html, '<turbo-frame data-bridgekit-pager-loaded="1000">…</turbo-frame>')
  assert.equal(loadedAt(html, 5000), 1000)
  assert.equal(pagerSource({ querySelector: () => ({ closest: () => null }) }), null)
  assert.equal(pagerSource({ querySelector: () => null }), null)
  assert.equal(pagerSource(undefined), null)
})

test("a page that comes from the server now is from now, and old after 30 seconds", () => {
  assert.equal(loadedAt(null, 5000), 5000)
  // From an app or a web half that doesn't say when.
  assert.equal(loadedAt("<turbo-frame>…</turbo-frame>", 5000), 5000)
  assert.equal(isOld(5000, 35_000), false)
  assert.equal(isOld(5000, 35_001), true)
  assert.equal(isOld(0), true)
})

test("a page is in use with the cursor in a field, a changed one or an open dialog", () => {
  const inUse = (fields, { activeElement = null, dialog = null } = {}) =>
    isInUse({ querySelector: () => dialog, querySelectorAll: () => fields }, { activeElement })
  const text = { type: "text", value: "Ana", defaultValue: "Ana" }

  assert.equal(inUse([ text, { type: "hidden", value: "1", defaultValue: "" } ]), false)
  assert.equal(inUse([ { type: "range", value: "50", defaultValue: "" } ]), false)
  assert.equal(inUse([ text ], { activeElement: text }), true)
  assert.equal(inUse([ { ...text, value: "Luis" } ]), true)
  assert.equal(inUse([ { type: "checkbox", checked: true, defaultChecked: false } ]), true)
  assert.equal(inUse([], { dialog: {} }), true)

  const select = (...options) => ({ type: "select-one", options: options.map(([ selected, defaultSelected ]) => ({ selected, defaultSelected })) })
  // The browser picks the first when the page picks none.
  assert.equal(inUse([ select([ true, false ], [ false, false ]) ]), false)
  assert.equal(inUse([ select([ true, false ], [ false, true ]) ]), true)
})
