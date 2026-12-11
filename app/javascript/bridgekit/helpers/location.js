// Pure helpers for the location controller (docs/components/location.md).
// No imports, so test/javascript runs them under plain Node.

export const LOCATION_FIELDS = [ "latitude", "longitude", "accuracy" ]
const STATUSES = [ "located", "denied", "unavailable" ]

// The native reply, checked: a location has finite coordinates in range,
// written as strings for the form (6 decimals, about 10 cm; accuracy in
// whole metres).
export function locationReply(data) {
  const status = STATUSES.includes(data?.status) ? data.status : "unavailable"
  if (status !== "located") return { status }
  const latitude = Number(data.latitude)
  const longitude = Number(data.longitude)
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude) || Math.abs(latitude) > 90 || Math.abs(longitude) > 180) {
    return { status: "unavailable" }
  }
  const reply = { status, latitude: latitude.toFixed(6), longitude: longitude.toFixed(6) }
  const accuracy = Number(data.accuracy)
  if (Number.isFinite(accuracy) && accuracy >= 0) reply.accuracy = String(Math.round(accuracy))
  return reply
}
