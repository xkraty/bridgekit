// Pure helpers for "calendar-event" (docs/components/calendar-event.md). No
// imports, so test/javascript runs them under plain Node.

export const CALENDAR_STATUSES = ["saved", "cancelled", "denied", "opened", "unavailable"]

// What "add" sends: the event the page rendered, its strings trimmed and
// the blank ones left out. Null without a title and a start.
export function calendarPayload(event = {}) {
  const payload = {}
  for (const key of ["title", "start", "end", "location", "notes", "url"]) {
    const value = event?.[key]
    if (typeof value === "string" && value.trim()) payload[key] = value.trim()
  }
  if (!payload.title || !payload.start) return null
  if (event.allDay === true) payload.allDay = true
  return payload
}

// The reply's status: a known one, else "opened" (the editor showed and
// said nothing back).
export function calendarStatus(data) {
  return CALENDAR_STATUSES.includes(data?.status) ? data.status : "opened"
}
