// node --test test/javascript/ — the document-scan controller's helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { base64Bytes, documentScanReply, documentScanRequest } from "../../app/javascript/bridgekit/helpers/document_scan.js"

test("asks for a PDF unless JPEGs, with a safe file name", () => {
  assert.deepEqual(documentScanRequest(), { format: "pdf", filename: "scan" })
  assert.deepEqual(documentScanRequest({ format: "jpeg", filename: "receipts/march.pdf" }), { format: "jpeg", filename: "receipts-march" })
})

test("a scan keeps only well-formed files", () => {
  const pdf = { name: "scan.pdf", type: "application/pdf", data: "JVBERi0=" }
  const reply = documentScanReply({ status: "scanned", pages: 3, files: [pdf, { name: "x.gif", type: "image/gif", data: "R0" }, { name: "", type: "image/jpeg", data: "x" }] })

  assert.deepEqual(reply, { status: "scanned", files: [pdf], pages: 3 })
})

test("a scan without files, or an unknown status, is unavailable", () => {
  assert.deepEqual(documentScanReply({ status: "scanned", files: [] }), { status: "unavailable" })
  assert.deepEqual(documentScanReply({ status: "huh" }), { status: "unavailable" })
  assert.deepEqual(documentScanReply({ status: "denied", files: [{}] }), { status: "denied" })
})

test("decodes base64 to bytes", () => {
  assert.deepEqual([...base64Bytes("JVBERi0=")], [0x25, 0x50, 0x44, 0x46, 0x2d])
})
