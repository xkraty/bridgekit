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
| `viewfinder:` | the default frame | The frame to aim with (iOS): a hash of the options below, or `false` for no frame, when codes read anywhere in the camera. |
| `class:`, `data:`, … | | Passed to the `<button>`; `data:` merges with bridgekit's. |

`viewfinder:` options, any of them; the rest keep bridgekit's own:

| Option | Default | Meaning |
|---|---|---|
| `aspect:` | `1`, or `2` when `formats:` are only barcodes | Width over height, 0.2 to 5. |
| `width:` | 260, or 340 when wider than tall | In points, 80 to 400; never wider than the screen less 32 points a side. |
| `radius:` | `18` | The frame's corner radius, in points, 0 to 40. |
| `color:` | white | The corner marks, `#rgb` or `#rrggbb`. |
| `dim:` | `0.45` | How dark the camera around the frame is, 0 (not at all) to 1 (black). |
| `hint:` | none | A line under the frame, such as "Point at the ticket's QR code". |

```erb
<%= render Bridgekit::Scan.new(label: "Scan ticket", field: "#ticket_code", formats: %i[qr],
      viewfinder: { color: "#34c759", dim: 0.6, hint: t(".aim") }) %>
```

An unknown option, or a colour that isn't hex, raises.

Events, on the button:

- `bridgekit--scan:result` with `detail: { status, value?, format? }` after every scan attempt.
- `bridgekit--scan:scanned` with `detail: { value, format }`, cancelable: `preventDefault()` skips the fill, submit and visit, for a page that handles the value itself.

UPC-A codes read as `ean13` with a leading `0` on both platforms.

## Web fallback

None: the button is hidden in browsers and in app builds without the
component (`bridgekit.css`), so keep the field typeable.

## Messages

Web → native: `scan` with `{ "formats": ["qr"], "viewfinder": { … } }` (an
empty list: every format; `"viewfinder": false` for no frame, left out for
the default one).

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
- **Android:** Google's code scanner (ML Kit through Play services): its own camera screen, with its own guide and highlight, so no `CAMERA` permission; `viewfinder:` doesn't apply there. bridgekit can't draw on that screen; an outline of its own would need a camera screen of bridgekit's, the `CAMERA` permission and the ML Kit model in the app. Its module downloads with Play services the first time; until it has, and on phones without Play services, the reply is `unavailable`.
