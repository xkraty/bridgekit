// node --test test/javascript/ — the verify controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { verifyProceeds, verifyStatus } from "../../app/javascript/bridgekit/helpers/verify.js"

test("reads the reply's status; anything unknown failed", () => {
  assert.equal(verifyStatus({ status: "verified" }), "verified")
  assert.equal(verifyStatus({ status: "nope" }), "failed")
  assert.equal(verifyStatus(undefined), "failed")
})

test("goes ahead when verified, and without a passcode unless strict", () => {
  assert.equal(verifyProceeds("verified"), true)
  assert.equal(verifyProceeds("unavailable"), true)
  assert.equal(verifyProceeds("unavailable", { strict: true }), false)
  assert.equal(verifyProceeds("cancelled"), false)
  assert.equal(verifyProceeds("failed"), false)
})
