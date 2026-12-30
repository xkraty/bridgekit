// node --test test/javascript/ — tabs' payload.
import { test } from "node:test"
import assert from "node:assert/strict"
import { tabsPayload } from "../../app/javascript/bridgekit/helpers/tabs.js"

test("the tabs' addresses are absolute, and the page's own goes along", () => {
  const tabs = [ { title: "Agenda", href: "/agenda", iosIcon: "calendar", androidIcon: "event" } ]
  assert.deepEqual(tabsPayload({ name: "main", tabs }, "https://example.test/session/new"), {
    name: "main",
    url: "https://example.test/session/new",
    tabs: [ { title: "Agenda", url: "https://example.test/agenda", iosIcon: "calendar", androidIcon: "event" } ]
  })
})

test("no tabs is an empty list", () => {
  assert.deepEqual(tabsPayload({ name: "none" }, "https://example.test/").tabs, [])
})
