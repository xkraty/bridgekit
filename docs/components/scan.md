# scan

A button that opens the camera to read a QR code or a barcode, then fills
a field, submits the form, or visits the URL the code holds: a ticket at
the door, a product's barcode, a QR code that links into the app.

| Half | File |
|---|---|
| Rails | `Bridgekit::Scan` (`app/components/bridgekit/scan.rb`) |
| Web | `bridgekit--scan` (`app/javascript/bridgekit/controllers/scan_controller.js`) |
| iOS | `ScanComponent` (`ios/Sources/Bridgekit/ScanComponent.swift`) |
| Android | `ScanComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ScanComponent.kt`) |

## Markup

```erb
<%= form_with model: @check_in do |form| %>
  <%= form.text_field :ticket_code %>
  <%= render Bridgekit::Scan.new(label: "Scan ticket", field: "#check_in_ticket_code", submit: true, formats: %i[qr]) %>
<% end %>

<%= render Bridgekit::Scan.new(label: "Scan a QR code", visit: true) %>
```

| Option | Default | Meaning |
|---|---|---|
| `label:` | | The button's text. A block, if given, is the content instead. |
| `field:` | | A CSS selector for the input the value goes into, looked up inside the button's form first, then the page. It gets bubbling `input` and `change` events. |
| `formats:` | every format | Any of `qr`, `aztec`, `datamatrix`, `pdf417`, `ean13`, `ean8`, `upce`, `code128`, `code39`, `code93`, `codabar`, `itf`. Fewer formats read faster and misread less. An unknown one raises. |
| `submit:` | `false` | Submits the button's form after filling (`requestSubmit`, so Turbo and validations run). |
| `visit:` | `false` | Visits the value when it is an `http(s)` URL on the page's own origin (a code can't send the person to another site). |
| `class:`, `data:`, … | | Passed to the `<button>`; `data:` merges with bridgekit's. |

Events, on the button:

- `bridgekit--scan:result` with `detail: { status, value?, format? }` after every scan attempt.
- `bridgekit--scan:scanned` with `detail: { value, format }`, cancelable: `preventDefault()` skips the fill, submit and visit, for a page that handles the value itself.

UPC-A codes read as `ean13` with a leading `0` on both platforms.

## Web fallback

None: the button is hidden in browsers and in app builds without the
component (`bridgekit.css`), so keep the field typeable.

## Messages

Web → native: `scan` with `{ "formats": ["qr"] }` (an empty list: every format).

Native → web, the reply:

```json
{ "status": "scanned", "value": "TICKET-4F2A", "format": "qr" }
```

`status` is `scanned`, `cancelled`, `denied` (no camera permission) or
`unavailable` (an unsupported device or system).

## Native rendering

- **iOS:** VisionKit's `DataScannerViewController` (iOS 16+, A12 chip or
  later) in a sheet with Cancel. A fixed viewfinder frame in the middle
  shows where to aim, the camera around it dimmed: a square, or a wide band
  when `formats:` are only barcodes (EAN, UPC, Code 128, …). Only codes
  inside the frame are read. The code the camera finds is outlined on
  its own four corners (a tilted or curved code keeps its shape), and the
  outline follows it as it moves. The first code read turns the outline
  solid with a success haptic for a moment, so the person sees what was
  read, then the sheet closes. The app's `Info.plist` needs `NSCameraUsageDescription`;
  iOS asks the first time.
- **Android:** Google's code scanner (ML Kit through Play services): its own camera screen, with its own guide and highlight, so no `CAMERA` permission. bridgekit can't draw on that screen; an outline of its own would need a camera screen of bridgekit's, the `CAMERA` permission and the ML Kit model in the app. Its module downloads with Play services the first time; until it has, and on phones without Play services, the reply is `unavailable`.
