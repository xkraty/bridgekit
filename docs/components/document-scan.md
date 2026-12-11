# document-scan

A button that opens the system's document scanner (edges found,
perspective fixed, several pages) and puts the scan into a file input as
one PDF, or as one JPEG a page: receipts, signed forms, IDs.

| Half | File |
|---|---|
| Rails | `Bridgekit::DocumentScan` (`app/components/bridgekit/document_scan.rb`) |
| Web | `bridgekit--document-scan` (`app/javascript/bridgekit/controllers/document_scan_controller.js`) |
| iOS | `DocumentScanComponent` (`ios/Sources/Bridgekit/DocumentScanComponent.swift`) |
| Android | `DocumentScanComponent` (`android/bridgekit/src/main/java/dev/bridgekit/DocumentScanComponent.kt`) |

## Markup

```erb
<%= form_with model: @expense do |form| %>
  <%= form.file_field :receipt, accept: "application/pdf,image/*" %>
  <%= render Bridgekit::DocumentScan.new(label: "Scan receipt", input: "#expense_receipt", filename: "receipt") %>
<% end %>
```

| Option | Default | Meaning |
|---|---|---|
| `input:` | | A CSS selector for the `<input type="file">`, looked up inside the button's form first. Every file goes in if it is `multiple`, else the first. It gets bubbling `input` and `change` events, so Active Storage direct uploads and previews notice. |
| `format:` | `:pdf` | `:pdf` (one file) or `:jpeg` (one file a page). |
| `filename:` | `scan` | The file's name, without extension. |
| `label:` | | The button's text; a block is its content instead. |

Events, on the button: `bridgekit--document-scan:result` with `{ status }`,
and on a scan `bridgekit--document-scan:scanned` with `{ files, pages }`
(`files` are `File`s), for a page that uploads them itself.

Pages are scaled to 2000 px on the long side and saved as JPEG at 0.7,
about 300 KB a page; the PDF holds those JPEGs at 150 dpi.

## Web fallback

None: the button is hidden in browsers and in app builds without the
component. The file input stays.

## Messages

Web → native: `scan` with `{ "format": "pdf", "filename": "receipt" }`.

Native → web, the reply (`data` in base64):

```json
{ "status": "scanned", "pages": 2, "files": [{ "name": "receipt.pdf", "type": "application/pdf", "data": "JVBERi0…" }] }
```

`status` is `scanned`, `cancelled`, `denied` (no camera) or `unavailable`.

## Native rendering

- **iOS:** VisionKit's `VNDocumentCameraViewController`. The app's
  `Info.plist` needs `NSCameraUsageDescription`.
- **Android:** ML Kit's document scanner (Play services' own screen, so no `CAMERA` permission; it also lets the person import from the gallery). `unavailable` without Play services. Pages come as ML Kit makes them.
