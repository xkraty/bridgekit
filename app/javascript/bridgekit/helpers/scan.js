// Pure helpers for the scan and document-scan controllers. No imports, so
// test/javascript runs them under plain Node.

// The barcode formats a page can ask for, in the names the messages use.
export const SCAN_FORMATS = [ "qr", "aztec", "datamatrix", "pdf417", "ean13", "ean8", "upce",
                              "code128", "code39", "code93", "codabar", "itf" ]

const STATUSES = [ "scanned", "cancelled", "denied", "unavailable" ]

// What "scan" sends: the known formats asked for, in a fixed order; none
// (every format) when the page names none it knows.
export function scanRequest(formats = []) {
  const wanted = new Set((formats || []).map(format => String(format).toLowerCase()))
  return { formats: SCAN_FORMATS.filter(format => wanted.has(format)) }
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
