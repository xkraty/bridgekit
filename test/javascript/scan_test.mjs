// node --test test/javascript/ — the scan controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { scanReply, scanRequest, viewfinderOptions, visitableURL } from "../../app/javascript/bridgekit/helpers/scan.js"

test("asks for the known formats in a fixed order, any case", () => {
  assert.deepEqual(scanRequest(["EAN13", "qr", "vhs"]), { formats: ["qr", "ean13"] })
})

test("no formats asked for is every format", () => {
  assert.deepEqual(scanRequest(), { formats: [] })
  assert.deepEqual(scanRequest(null), { formats: [] })
})

test("a scan carries its value and a known format", () => {
  assert.deepEqual(scanReply({ status: "scanned", value: "4006381333931", format: "ean13" }),
                   { status: "scanned", value: "4006381333931", format: "ean13" })
  assert.equal(scanReply({ status: "scanned", value: "x", format: "morse" }).format, null)
})

test("anything else carries only its status", () => {
  assert.deepEqual(scanReply({ status: "cancelled", value: "x" }), { status: "cancelled" })
  assert.deepEqual(scanReply({ status: "denied" }), { status: "denied" })
})

test("an unknown status, or a scan without a value, is unavailable", () => {
  assert.deepEqual(scanReply({ status: "maybe" }), { status: "unavailable" })
  assert.deepEqual(scanReply({ status: "scanned", value: "" }), { status: "unavailable" })
  assert.deepEqual(scanReply(undefined), { status: "unavailable" })
})

test("visits only absolute URLs on the page's own origin", () => {
  const origin = "https://app.example.com"
  assert.equal(visitableURL("https://app.example.com/tickets/42", origin), "https://app.example.com/tickets/42")
  assert.equal(visitableURL("https://evil.example.com/tickets/42", origin), null)
  assert.equal(visitableURL("/tickets/42", origin), null)
  assert.equal(visitableURL("javascript:alert(1)", origin), null)
  assert.equal(visitableURL("TICKET-42", origin), null)
})

test("the viewfinder options are checked and clamped", () => {
  assert.deepEqual(scanRequest(["qr"], JSON.stringify({ aspect: 9, width: 20, radius: 8, color: "#0a0", dim: 2, hint: " Aim ", extra: 1 })),
                   { formats: ["qr"], viewfinder: { aspect: 5, width: 80, radius: 8, color: "#0a0", dim: 1, hint: "Aim" } })
  assert.deepEqual(scanRequest(["qr"], "false"), { formats: ["qr"], viewfinder: false })
  assert.deepEqual(scanRequest(["qr"], ""), { formats: ["qr"] })
  assert.equal(viewfinderOptions("nope"), null)
  assert.deepEqual(viewfinderOptions({ color: "green" }), {})
})
