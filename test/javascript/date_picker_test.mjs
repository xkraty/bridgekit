// node --test test/javascript/ — the date-picker controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { datePickerRequest, datePickerValue, dayMarks, marksURL } from "../../app/javascript/bridgekit/helpers/date_picker.js"

const input = attributes => ({ type: "date", value: "", min: "", max: "", step: "", required: false, ...attributes })

test("sends the mode, value and bounds the input has", () => {
  assert.deepEqual(datePickerRequest(input({ value: "2026-12-11", min: "2026-01-01", required: true })),
                   { mode: "date", minuteInterval: 1, clearable: false, value: "2026-12-11", min: "2026-01-01" })
  assert.equal(datePickerRequest(input({ type: "datetime-local" })).mode, "datetime")
  assert.equal(datePickerRequest(input({ type: "text" })), null)
})

test("the minute step is the page's, else the input's step, else 1", () => {
  assert.equal(datePickerRequest(input({ type: "time" }), { minuteInterval: 15 }).minuteInterval, 15)
  assert.equal(datePickerRequest(input({ type: "time", step: "900" })).minuteInterval, 15)
  assert.equal(datePickerRequest(input({ type: "time", step: "45" })).minuteInterval, 1)
  assert.equal(datePickerRequest(input({ type: "time" }), { minuteInterval: 7 }).minuteInterval, 1)
})

test("carries a title when given", () => {
  assert.equal(datePickerRequest(input(), { title: "Birthday" }).title, "Birthday")
})

test("writes a picked value in the mode's format, clears on cleared", () => {
  assert.equal(datePickerValue({ status: "picked", value: "2026-12-11" }, "date"), "2026-12-11")
  assert.equal(datePickerValue({ status: "picked", value: "09:15" }, "time"), "09:15")
  assert.equal(datePickerValue({ status: "picked", value: "2026-12-11T09:15" }, "datetime"), "2026-12-11T09:15")
  assert.equal(datePickerValue({ status: "picked", value: "2026-12-11" }, "time"), null)
  assert.equal(datePickerValue({ status: "cleared" }, "date"), "")
  assert.equal(datePickerValue({ status: "cancelled" }, "date"), null)
  assert.equal(datePickerValue(undefined, "date"), null)
})

test("a tap picks a date, with a button for today, in the page's language", () => {
  const request = datePickerRequest(input(), { immediate: true, today: "Oggi", locale: "it" })
  assert.equal(request.immediate, true)
  assert.equal(request.today, "Oggi")
  assert.equal(request.locale, "it")
})

test("only a date can be immediate", () => {
  const request = datePickerRequest(input({ type: "time" }), { immediate: true, today: "Oggi" })
  assert.equal("immediate" in request, false)
  assert.equal("today" in request, false)
})

test("asks for marks only when the page has them, a month at a time", () => {
  assert.equal(datePickerRequest(input(), { immediate: true, marks: "/months/{month}" }).marks, true)
  assert.equal("marks" in datePickerRequest(input(), { immediate: true, marks: "" }), false)
  assert.equal(marksURL("/months/{month}", { status: "month", value: "2026-12" }), "/months/2026-12")
  assert.equal(marksURL("/months/{month}", { status: "picked", value: "2026-12-11" }), null)
  assert.equal(marksURL("", { status: "month", value: "2026-12" }), null)
})

test("keeps the days whose fill is a number, within 0 and 1", () => {
  assert.deepEqual(dayMarks({ "2026-12-30": 0.6, "2026-12-31": 3, "2026-12-29": "full", note: 1 }), { "2026-12-30": 0.6, "2026-12-31": 1 })
  assert.deepEqual(dayMarks(null), {})
})
