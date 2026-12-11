# share

A share button in the navigation bar that opens the system share sheet
for the page's URL (or another), or the share sheet from a button of the
page's. Based on the share component of
[joemasilotti/bridge-components](https://github.com/joemasilotti/bridge-components)
(MIT); its markup works unchanged.

| Half | File |
|---|---|
| Web | `bridgekit--share` (`app/javascript/bridgekit/controllers/share_controller.js`) |
| iOS | `ShareComponent` (`ios/Sources/Bridgekit/ShareComponent.swift`) |
| Android | `ShareComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ShareComponent.kt`) |

## Markup

```html
<!-- A share button for this page -->
<meta data-controller="bridgekit--share">

<!-- For another URL, in another colour -->
<meta data-controller="bridgekit--share" data-bridge-url="https://agendyo.com/b/rita" data-bridge-color="#804F9F">

<!-- No bar button: the sheet opens from a button of the page's -->
<button data-controller="bridgekit--share" data-bridgekit--share-hidden-value="true"
        data-action="bridgekit--share#share" data-bridgekit-requires="share">Share</button>
```

| Attribute | Default | Meaning |
|---|---|---|
| `data-bridge-url` | the page's URL | What is shared. |
| `data-bridge-color` | the app's (see [colours](colors.md)) | The button's colour: a hex or an app colour's name. |
| `data-bridgekit--share-hidden-value` | `false` | `true`: no button in the bar; the `share` action opens the sheet. |

## Web fallback

None. Browsers never load the controller; hide a page button outside the
apps with `data-bridgekit-requires="share"`.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ url, color? }` | When the element appears, unless hidden. |
| `share` | `{ url }` | The `share` action. |
| `disconnect` | `{}` | The element went away (unless hidden): the button goes. |

No reply.

## Native rendering

- **iOS:** a `UIBarButtonItem` (SF Symbol `square.and.arrow.up`) after
  whatever is on the right of the bar, so nav-button's buttons stay;
  `UIActivityViewController` with the URL, a popover from the button on
  iPad.
- **Android:** a toolbar menu item (a Material share icon, tinted like
  the toolbar's icons), after nav-button's; `Intent.ACTION_SEND` in the
  system chooser. It doesn't outlive the page that asked for it.
