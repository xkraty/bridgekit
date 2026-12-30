// Pure helpers for the date-picker controller (docs/components/date-picker.md).
// No imports, so test/javascript runs them under plain Node.

export const MODES = { date: "date", time: "time", "datetime-local": "datetime" }
const MINUTE_INTERVALS = [ 1, 2, 3, 4, 5, 6, 10, 12, 15, 20, 30 ]

// What "pick" sends for an <input type="date|time|datetime-local">: the
// mode, the value and bounds as the input has them, the minute step (the
// page's, else the input's step in seconds; one iOS's wheels can show), a
// title, whether the field may be cleared, the page's language, and for a
// date whether a tap picks it, with a button for today.
export function datePickerRequest(input, { minuteInterval, title, immediate, today, locale } = {}) {
  const mode = MODES[input.type]
  if (!mode) return null
  const request = { mode, minuteInterval: minuteStep(minuteInterval, input.step), clearable: !input.required }
  for (const key of [ "value", "min", "max" ]) {
    if (input[key]) request[key] = input[key]
  }
  if (title) request.title = title
  if (locale) request.locale = locale
  if (immediate && mode === "date") {
    request.immediate = true
    if (today) request.today = today
  }
  return request
}

function minuteStep(minuteInterval, step) {
  const fromStep = Number(step) > 0 && Number(step) % 60 === 0 ? Number(step) / 60 : 1
  const minutes = Number(minuteInterval) || fromStep
  return MINUTE_INTERVALS.includes(minutes) ? minutes : 1
}

// The native reply: the value to write ("" clears), or null to leave the
// field alone. Only a value in the mode's own format is written.
export function datePickerValue(data, mode) {
  if (data?.status === "cleared") return ""
  if (data?.status !== "picked" || typeof data.value !== "string") return null
  const formats = { date: /^\d{4}-\d{2}-\d{2}$/, time: /^\d{2}:\d{2}$/, datetime: /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/ }
  return formats[mode]?.test(data.value) ? data.value : null
}
