// node --test test/javascript/ — the day-pager controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { dayPagerDate, dayPagerUrl } from "../../app/javascript/bridgekit/helpers/day_pager.js"

test("shows the link's day, else the one picked in the field", () => {
  assert.equal(dayPagerDate({ params: { date: "2026-12-31" }, target: { value: "x" } }), "2026-12-31")
  assert.equal(dayPagerDate({ params: {}, target: { value: "2027-01-01" } }), "2027-01-01")
})

test("shows nothing for a cleared field or anything else that is no day", () => {
  assert.equal(dayPagerDate({ params: {}, target: { value: "" } }), null)
  assert.equal(dayPagerDate({ params: { date: "tomorrow" } }), null)
})

test("gives the days' address its origin and keeps the place of the date", () => {
  assert.equal(dayPagerUrl("/days/{date}?scope=team", "https://example.test"), "https://example.test/days/{date}?scope=team")
  assert.equal(dayPagerUrl("https://other.test/{date}", "https://example.test"), "https://other.test/{date}")
})
