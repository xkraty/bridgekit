// node --test test/javascript/ — the sign-in controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { providerAvailable, signInFields, signInReply } from "../../app/javascript/bridgekit/helpers/sign_in.js"

const ios = "Mozilla/5.0 (iPhone) Hotwire Native iOS; Turbo Native iOS"
const android = "Mozilla/5.0 (Linux; Android 15) Hotwire Native Android; Turbo Native Android"

test("Apple is native on iOS only; Google on both", () => {
  assert.equal(providerAvailable("apple", ios), true)
  assert.equal(providerAvailable("apple", android), false)
  assert.equal(providerAvailable("google", android), true)
  assert.equal(providerAvailable("facebook", ios), false)
})

test("a sign-in keeps the token and what came with it", () => {
  const reply = signInReply({ status: "signed-in", provider: "apple", idToken: "eyJ", authorizationCode: "c1",
                              nonce: "n1", email: "rita@example.com", givenName: "Rita", familyName: "", extra: "x" })

  assert.deepEqual(reply, { status: "signed-in", provider: "apple", idToken: "eyJ", authorizationCode: "c1",
                            nonce: "n1", email: "rita@example.com", givenName: "Rita" })
})

test("a sign-in without a token failed", () => {
  assert.deepEqual(signInReply({ status: "signed-in", provider: "google" }), { status: "failed", error: "no id token" })
})

test("anything else carries its status and error only", () => {
  assert.deepEqual(signInReply({ status: "cancelled", idToken: "eyJ" }), { status: "cancelled" })
  assert.deepEqual(signInReply({ status: "failed", error: "network" }), { status: "failed", error: "network" })
  assert.deepEqual(signInReply(undefined), { status: "failed" })
})

test("posts the fields in Rails' names, scoped when asked", () => {
  const reply = { status: "signed-in", provider: "google", idToken: "eyJ", givenName: "Rita" }

  assert.deepEqual(signInFields(reply), [["provider", "google"], ["id_token", "eyJ"], ["given_name", "Rita"]])
  assert.deepEqual(signInFields(reply, "session").map(([name]) => name),
                   ["session[provider]", "session[id_token]", "session[given_name]"])
})
