// Pure helpers for the scan and document-scan controllers. No imports, so
// test/javascript runs them under plain Node.

// The barcode formats a page can ask for, in the names the messages use.
export const SCAN_FORMATS = [ "qr", "aztec", "datamatrix", "pdf417", "ean13", "ean8", "upce",
                              "code128", "code39", "code93", "codabar", "itf" ]

const STATUSES = [ "scanned", "cancelled", "denied", "unavailable" ]

// What "scan" sends: the known formats asked for, in a fixed order; none
// (every format) when the page names none it knows. With a viewfinder
// value (Bridgekit::Scan's viewfinder:, as JSON): false for no frame, or its
// options checked and clamped; anything else is left out (the default).
export function scanRequest(formats = [], viewfinder = "") {
  const wanted = new Set((formats || []).map(format => String(format).toLowerCase()))
  const request = { formats: SCAN_FORMATS.filter(format => wanted.has(format)) }
  const frame = viewfinderOptions(viewfinder)
  if (frame !== null) request.viewfinder = frame
  return request
}

const clamp = (value, min, max) => typeof value === "number" && Number.isFinite(value) ? Math.min(max, Math.max(min, value)) : undefined

// The viewfinder's options: false, an object of the known ones, or null.
export function viewfinderOptions(value) {
  let parsed = value
  if (typeof value === "string") {
    if (!value.trim()) return null
    try { parsed = JSON.parse(value) } catch { return null }
  }
  if (parsed === false) return false
  if (!parsed || typeof parsed !== "object") return null

  const options = {
    aspect: clamp(parsed.aspect, 0.2, 5),
    width: clamp(parsed.width, 80, 400),
    radius: clamp(parsed.radius, 0, 40),
    color: typeof parsed.color === "string" && /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.test(parsed.color) ? parsed.color : undefined,
    dim: clamp(parsed.dim, 0, 1),
    hint: typeof parsed.hint === "string" && parsed.hint.trim() ? parsed.hint.trim() : undefined
  }
  return Object.fromEntries(Object.entries(options).filter(([ , option ]) => option !== undefined))
}

// The native reply, checked: an unknown status is "unavailable", and only a
// scan carries a value.
export function scanReply(data) {
  const status = STATUSES.includes(data?.status) ? data.status : "unavailable"
  if (status !== "scanned" || typeof data.value !== "string" || data.value === "") {
    return { status: status === "scanned" ? "unavailable" : status }
  }
  return { status, value: data.value, format: SCAN_FORMATS.includes(data.format) ? data.format : null }
}

// The URL to visit for a scanned value: only an http(s) URL on the page's
// own origin, so a code can't send the person to another site in the app.
export function visitableURL(value, origin) {
  try {
    const url = new URL(value, origin)
    return /^https?:$/.test(url.protocol) && url.origin === origin && /^https?:/i.test(value.trim()) ? url.href : null
  } catch {
    return null
  }
}
