// Pure helpers for the verify controller (docs/components/verify.md). No
// imports, so test/javascript runs them under plain Node.

const STATUSES = [ "verified", "cancelled", "failed", "unavailable" ]

// The native reply's status; anything unknown failed.
export function verifyStatus(data) {
  return STATUSES.includes(data?.status) ? data.status : "failed"
}

// Whether the action goes ahead: when verified, and when the phone has no
// passcode to check against, unless the page is strict.
export function verifyProceeds(status, { strict = false } = {}) {
  return status === "verified" || (status === "unavailable" && !strict)
}
