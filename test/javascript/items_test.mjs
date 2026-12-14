// node --test test/javascript/ — the pure helpers the picker controllers share.
import { test } from "node:test"
import assert from "node:assert/strict"
import { itemPayload, selectItem, watchItems, ITEM_ATTRIBUTES } from "../../app/javascript/bridgekit/helpers/items.js"

const element = (dataset, textContent = "") => ({ dataset, textContent })

test("sends the title, selection and both platforms' icons", () => {
  const payload = itemPayload(element({
    bridgeTitle: "Rita", bridgeSelected: "true", bridgeIosIcon: "person.crop.circle", bridgeAndroidIcon: "person"
  }))

  assert.deepEqual(payload, { title: "Rita", selected: true, iosIcon: "person.crop.circle", androidIcon: "person" })
})

test("leaves out icons that aren't set and treats a missing selected as false", () => {
  assert.deepEqual(itemPayload(element({ bridgeTitle: "Everyone" })), { title: "Everyone", selected: false })
})

test("falls back to the element's text for the title", () => {
  assert.equal(itemPayload(element({}, "  Javi \n")).title, "Javi")
})

test("sends destructive only when asked to and set", () => {
  const item = element({ bridgeTitle: "Sign out", bridgeDestructive: "true" })

  assert.equal(itemPayload(item).destructive, true)
  assert.equal(itemPayload(item, { destructive: false }).destructive, undefined)
})

test("coalesces a burst of mutations into one callback", () => {
  const observed = []
  globalThis.MutationObserver = class {
    constructor(callback) { this.callback = callback }
    observe(target, options) { observed.push(options) }
    disconnect() {}
  }
  const queue = []
  let calls = 0

  const observer = watchItems({}, () => calls++, { schedule: fn => queue.push(fn) })
  observer.callback([])
  observer.callback([])
  queue.forEach(fn => fn())

  assert.equal(calls, 1)
  assert.deepEqual(observed[0].attributeFilter, ITEM_ATTRIBUTES)
  delete globalThis.MutationObserver
})

test("itemPayload carries a colour only when the item has one", () => {
  assert.equal(itemPayload(element({ bridgeTitle: "Delete", bridgeColor: " #d33 " })).color, "#d33")
  assert.equal(itemPayload(element({ bridgeTitle: "Save", bridgeColor: "BrandGreen" })).color, "BrandGreen")
  assert.equal("color" in itemPayload(element({ bridgeTitle: "Save", bridgeColor: "  " })), false)
  assert.ok(ITEM_ATTRIBUTES.includes("data-bridge-color"))
})

test("selectItem selects the chosen item and clears the others", () => {
  const item = () => {
    const attributes = new Map()
    return {
      attributes,
      setAttribute: (name, value) => attributes.set(name, value),
      removeAttribute: name => attributes.delete(name)
    }
  }
  const [day, week] = [item(), item()]
  day.setAttribute("aria-current", "page")

  selectItem([day, week], week)

  assert.equal(day.attributes.get("data-bridge-selected"), "false")
  assert.equal(day.attributes.has("aria-current"), false)
  assert.equal(week.attributes.get("data-bridge-selected"), "true")
  assert.equal(week.attributes.get("aria-current"), "page")
})
