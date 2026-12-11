// node --test test/javascript/ — the payloads of "push" and "permissions".
import { test } from "node:test"
import assert from "node:assert/strict"
import { pushReply, pushRequest, permissionsReply, PERMISSIONS } from "../../app/javascript/bridgekit/helpers/push.js"

test("pushReply keeps a token only with permission", () => {
  assert.deepEqual(pushReply({ authorization: "granted", platform: "apple", device: "iPhone", token: " a1b2 " }),
                   { authorization: "granted", platform: "apple", device: "iPhone", token: "a1b2" })
  assert.deepEqual(pushReply({ authorization: "denied", platform: "google", device: "Pixel", token: "a1b2" }),
                   { authorization: "denied", platform: "google", device: "Pixel" })
  assert.deepEqual(pushReply({ authorization: "granted", platform: "apple", device: "iPhone", token: "" }),
                   { authorization: "granted", platform: "apple", device: "iPhone" })
})

test("pushReply reads the reply defensively", () => {
  assert.deepEqual(pushReply({ authorization: "maybe", platform: "nokia", device: 3 }),
                   { authorization: "undetermined", platform: "", device: "" })
  assert.deepEqual(pushReply(undefined), { authorization: "undetermined", platform: "", device: "" })
})

test("pushRequest posts the token to url, nested under the param", () => {
  const reply = { authorization: "granted", platform: "apple", device: "iPhone", token: "a1b2" }

  assert.deepEqual(pushRequest(reply, { url: "/notification_tokens", authorizationUrl: "/notification_tokens/authorization" }), {
    url: "/notification_tokens",
    body: { notification_token: { token: "a1b2", platform: "apple", device: "iPhone", authorization: "granted" } }
  })
  assert.deepEqual(pushRequest(reply, { url: "/devices", param: "device" }).body,
                   { device: { token: "a1b2", platform: "apple", device: "iPhone", authorization: "granted" } })
})

test("pushRequest posts a 'no' to the authorization url only", () => {
  const reply = { authorization: "denied", platform: "apple", device: "iPhone" }

  assert.deepEqual(pushRequest(reply, { url: "/t", authorizationUrl: "/t/authorization", param: "" }), {
    url: "/t/authorization",
    body: { notification_token: { token: "", platform: "apple", device: "iPhone", authorization: "denied" } }
  })
  assert.equal(pushRequest(reply, { url: "/t" }), null)
  assert.equal(pushRequest({ ...reply, authorization: "granted", token: "a1" }, {}), null)
})

test("permissionsReply has a known status for every permission", () => {
  assert.deepEqual(permissionsReply({ notifications: "granted", contacts: "limited", camera: "denied", location: "sometimes", photos: "granted" }),
                   { notifications: "granted", contacts: "limited", camera: "denied", location: "undetermined" })
  assert.deepEqual(Object.keys(permissionsReply(undefined)), PERMISSIONS)
})
