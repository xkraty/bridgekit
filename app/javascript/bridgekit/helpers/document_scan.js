// Pure helpers for the document-scan controller (docs/components/document-scan.md).
// No imports, so test/javascript runs them under plain Node.

const STATUSES = [ "scanned", "cancelled", "denied", "unavailable" ]
const TYPES = { pdf: "application/pdf", jpeg: "image/jpeg" }

// The native reply, checked: a scan carries at least one file of a known
// type, each { name, type, data } with data in base64.
export function documentScanReply(data) {
  const status = STATUSES.includes(data?.status) ? data.status : "unavailable"
  if (status !== "scanned") return { status }
  const files = (Array.isArray(data.files) ? data.files : []).filter(file =>
    typeof file?.name === "string" && file.name && Object.values(TYPES).includes(file.type) &&
    typeof file.data === "string" && file.data)
  return files.length ? { status, files, pages: Number(data.pages) || files.length } : { status: "unavailable" }
}

// What "scan" sends: the format (pdf unless jpeg) and the file name without
// its extension.
export function documentScanRequest({ format, filename } = {}) {
  const name = String(filename || "").trim().replace(/[\/\\:]/g, "-").replace(/\.(pdf|jpe?g)$/i, "")
  return { format: format === "jpeg" ? "jpeg" : "pdf", filename: name || "scan" }
}

// Base64 to bytes, without Buffer, so it runs in the web view.
export function base64Bytes(base64) {
  const binary = atob(base64)
  const bytes = new Uint8Array(binary.length)
  for (let index = 0; index < binary.length; index++) bytes[index] = binary.charCodeAt(index)
  return bytes
}
