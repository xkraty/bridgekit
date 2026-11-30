// Pure helpers for the payloads of "lock" (docs/components/lock.md). No
// imports, so test/javascript runs them under plain Node.

export const LOCK_KINDS = ["faceID", "touchID", "opticID", "fingerprint", "face", "biometrics", "passcode", "none"]
export const LOCK_AFTER_MAX = 3600

// What "connect" and "enable" send: the strings that are set, and `after` as
// whole seconds, 0–3600. A blank or unreadable value is left out, so the
// native side keeps what it has.
export function lockPayload({ title, button, after } = {}) {
  const payload = {}
  if (typeof title === "string" && title.trim()) payload.title = title.trim()
  if (typeof button === "string" && button.trim()) payload.button = button.trim()
  const seconds = Number(after)
  if (after !== "" && after !== null && after !== undefined && Number.isFinite(seconds)) {
    payload.after = Math.min(Math.max(Math.round(seconds), 0), LOCK_AFTER_MAX)
  }
  return payload
}

// The native reply, read defensively: a kind it doesn't know is "none", and
// a phone that can't lock is never enabled.
export function lockReply(data = {}) {
  const available = data?.available === true
  const kind = LOCK_KINDS.includes(data?.kind) ? data.kind : "none"
  return { available, kind, enabled: available && data?.enabled === true }
}
