// node --test test/javascript/ — nav-button's menu buttons.
import { test } from "node:test"
import assert from "node:assert/strict"
import { menuItems, navButtonChoice } from "../../app/javascript/bridgekit/helpers/nav_button.js"

const menu = items => ({
  dataset: { bridgeMenu: "true" },
  querySelectorAll: selector => {
    assert.equal(selector, '[data-bridgekit--nav-button-menu-target~="item"]')
    return items
  }
})
const button = { dataset: {} }

test("a plain button has no menu items", () => {
  assert.equal(menuItems(button), null)
})

test("a menu button's items are its menu targets, in order", () => {
  assert.deepEqual(menuItems(menu([ "share", "delete" ])), [ "share", "delete" ])
})

test("a reply with only an index picks the button", () => {
  assert.equal(navButtonChoice([ button ], { index: 0 }), button)
})

test("a reply with an item picks that item of the menu", () => {
  const actions = menu([ "share", "delete" ])
  assert.equal(navButtonChoice([ button, actions ], { index: 1, item: 1 }), "delete")
})

test("an index or item out of range picks nothing", () => {
  assert.equal(navButtonChoice([ button ], { index: 3 }), null)
  assert.equal(navButtonChoice([ menu([ "share" ]) ], { index: 0, item: 4 }), null)
  assert.equal(navButtonChoice([ button ], { index: 0, item: 0 }), null)
})
