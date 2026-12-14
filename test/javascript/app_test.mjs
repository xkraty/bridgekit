// node --test test/javascript/ — the shortcuts and app-update helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { alertPayload, appUpdateStatus, compareVersions, minimumFor, shortcutItems } from "../../app/javascript/bridgekit/helpers/app.js"

const base = "https://app.example.com/agenda"

test("shortcuts are absolute, on the app's origin, at most four", () => {
  const items = shortcutItems([
    { title: " New booking ", href: "/bookings/new", icon: "plus", subtitle: "" },
    { title: "Elsewhere", href: "https://evil.example.com/" },
    { title: "", href: "/x" },
    { title: "Agenda", href: "/agenda" }, { title: "Clients", href: "/clients" },
    { title: "Settings", href: "/settings" }, { title: "Fifth", href: "/fifth" }
  ], base)

  assert.deepEqual(items[0], { title: "New booking", url: "https://app.example.com/bookings/new", icon: "plus" })
  assert.deepEqual(items.map(item => item.title), ["New booking", "Agenda", "Clients", "Settings"])
})

test("no items is an empty list, which clears them", () => {
  assert.deepEqual(shortcutItems(undefined, base), [])
})

test("versions compare by number", () => {
  assert.equal(compareVersions("1.10", "1.9"), 1)
  assert.equal(compareVersions("1.4", "1.4.0"), 0)
  assert.equal(compareVersions("1.3.9", "1.4"), -1)
  assert.equal(compareVersions("2.0.0-beta", "2.0.0"), 0)
})

test("the minimum is one for both or one per platform", () => {
  assert.equal(minimumFor("1.4.0", "ios"), "1.4.0")
  assert.equal(minimumFor({ ios: "1.4.0", android: "1.3.0" }, "android"), "1.3.0")
  assert.equal(minimumFor({ ios: "1.4.0" }, "android"), "")
})

test("outdated when this build is older than the minimum", () => {
  assert.deepEqual(appUpdateStatus({ platform: "ios", version: "1.3.2", build: "57" }, "1.4"),
                   { platform: "ios", version: "1.3.2", build: "57", outdated: true })
  assert.equal(appUpdateStatus({ platform: "ios", version: "1.4.0" }, "1.4").outdated, false)
  assert.equal(appUpdateStatus({ platform: "android", version: "1.0" }, { ios: "2.0" }).outdated, false)
  assert.equal(appUpdateStatus(undefined, "1.0").outdated, false)
})

test("the alert payload is checked, and carries the App Store id", () => {
  const alert = JSON.stringify({ title: " Update available ", message: "New", update: "Update", later: "Later", required: false, extra: 1 })
  assert.deepEqual(alertPayload(alert, "645"),
                   { title: "Update available", message: "New", update: "Update", later: "Later", required: false, appStoreId: "645" })
  assert.equal(alertPayload(JSON.stringify({ title: "T", update: "U" })), null)
  assert.deepEqual(alertPayload({ title: "T", update: "U", required: true }), { title: "T", message: "", update: "U", later: "", required: true })
  assert.equal(alertPayload(""), null)
  assert.equal(alertPayload("nope"), null)
})
