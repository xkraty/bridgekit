# preview

A link to a file (a PDF invoice, a ticket, a spreadsheet, an image)
that opens in the system's viewer, with its share button, so the person
can save, print or send it. The web view shows a PDF but can't do any of
that.

| Half | File |
|---|---|
| Rails | `Bridgekit::Preview.data` (`app/components/bridgekit/preview.rb`) |
| Web | `bridgekit--preview` (`app/javascript/bridgekit/controllers/preview_controller.js`) |
| iOS | `PreviewComponent` (`ios/Sources/Bridgekit/PreviewComponent.swift`) |
| Android | `PreviewComponent` (`android/bridgekit/src/main/java/dev/bridgekit/PreviewComponent.kt`) |

## Markup

```erb
<%= link_to "Invoice", invoice_path(@invoice, format: :pdf), data: Bridgekit::Preview.data %>
<%= link_to "Ticket", ticket_path(@ticket, format: :pdf),
      data: Bridgekit::Preview.data(filename: "ticket-#{@ticket.number}.pdf") %>
```

| Option | Default | Meaning |
|---|---|---|
| `filename:` | the server's `Content-Disposition` name, else the URL's | The file's name in the viewer and when shared. |
| `data:` | | The link's own data, merged. |

The app downloads the file with the web view's own cookies, so a file
behind sign-in works. While it downloads, the link has
`aria-busy="true"`. `bridgekit--preview:result` fires with `{ status }`:
`shown` or `failed` (a non-2xx answer, no network). Serve files with
`send_data … disposition: :inline` or `:attachment`; either works.

## Web fallback

A plain link.

## Messages

Web → native: `open` with `{ "url": "https://app.example.com/invoices/7.pdf", "filename": "invoice-7.pdf" }`.
Native → web, the reply: `{ "status": "shown" }`.

## Native rendering

- **iOS:** `WKWebView.startDownload` (the web view's session) to a folder
  of its own in the temporary folder, then `QLPreviewController`. The file
  is deleted when the viewer closes.
- **Android:** Downloads with the WebView's cookies for the URL into the cache, then `ACTION_VIEW` through bridgekit's own `FileProvider` (declared in the library's manifest, authority `<applicationId>.bridgekit.files`) with a read grant, in a chooser of viewers.
