// node --test test/javascript/ — the contacts controller's reply helper.
import { test } from "node:test"
import assert from "node:assert/strict"
import { contactsReply } from "../../app/javascript/bridgekit/helpers/address_book.js"

test("passes the contacts on with their status", () => {
  const reply = contactsReply({ status: "limited", contacts: [{ name: "Ana", phones: ["600111222", "928000000"] }] })

  assert.deepEqual(reply, { status: "limited", contacts: [{ name: "Ana", phones: ["600111222", "928000000"] }] })
})

test("a denial carries no contacts", () => {
  assert.deepEqual(contactsReply({ status: "denied", contacts: [{ name: "Ana" }] }), { status: "denied", contacts: [] })
})

test("an unknown or missing status is a denial", () => {
  assert.equal(contactsReply({ status: "maybe" }).status, "denied")
  assert.equal(contactsReply(undefined).status, "denied")
})

test("drops nameless entries and anything that isn't a phone string", () => {
  const reply = contactsReply({ status: "authorized", contacts: [
    { name: "  ", phones: ["600"] }, { phones: ["601"] }, { name: " Marta " }, { name: "Pepe", phones: ["928", 5, ""] }
  ] })

  assert.deepEqual(reply.contacts, [{ name: "Marta", phones: [] }, { name: "Pepe", phones: ["928"] }])
})
