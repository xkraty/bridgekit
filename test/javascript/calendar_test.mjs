// node --test test/javascript/ — the payloads of "calendar-event".
import { test } from "node:test"
import assert from "node:assert/strict"
import { calendarPayload, calendarStatus } from "../../app/javascript/bridgekit/helpers/calendar.js"

test("calendarPayload keeps the set strings and allDay", () => {
  assert.deepEqual(calendarPayload({ title: " Haircut ", start: "2026-12-11T15:30:00+01:00", end: "", location: "Via Roma 1", allDay: true }),
                   { title: "Haircut", start: "2026-12-11T15:30:00+01:00", location: "Via Roma 1", allDay: true })
})

test("calendarPayload needs a title and a start", () => {
  assert.equal(calendarPayload({ title: "Haircut" }), null)
  assert.equal(calendarPayload({ start: "2026-12-11" }), null)
  assert.equal(calendarPayload(undefined), null)
})

test("calendarStatus reads the reply defensively", () => {
  assert.equal(calendarStatus({ status: "saved" }), "saved")
  assert.equal(calendarStatus({ status: "maybe" }), "opened")
  assert.equal(calendarStatus(undefined), "opened")
})
