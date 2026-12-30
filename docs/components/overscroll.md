# overscroll

The colours behind the page when it is pulled past its top or bottom edge,
so a page with a dark header and a light footer doesn't bounce over the
wrong one.

| Half | File |
|---|---|
| Rails | `Bridgekit::Overscroll` (`app/components/bridgekit/overscroll.rb`) |
| Web | `bridgekit--overscroll` (`app/javascript/bridgekit/controllers/overscroll_controller.js`) |
| iOS | `OverscrollComponent` (`ios/Sources/Bridgekit/OverscrollComponent.swift`) |
| Android | None: Android 12 and later stretch the page, so nothing shows behind it |

## Markup

On a page, or in the layout for all of them (one per page):

```erb
<%= render Bridgekit::Overscroll.new(top: "#1E293B", bottom: "#FFFFFF") %>
<%= render Bridgekit::Overscroll.new(top: { light: "#F8FAFC", dark: "#0F172A" }) %>
```

| Option | Default | Meaning |
|---|---|---|
| `top:` | required | The colour above the page. |
| `bottom:` | `top:` | The colour below it. |

A colour is a hex, the name of a colour the app ships (see
[colours](colors.md)), or `{ light:, dark: }` with one for each mode.

A page with one background needs none of this: iOS already uses the colour
of the page's `body`.

## Web fallback

None: the element is hidden and empty. In browsers the page's own
background shows.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ top, topDark?, bottom, bottomDark? }` | On connect, on a cache restore, and when a colour changes. |
| `disconnect` | `{}` | The element left the page; iOS goes back to the page's background. |

No reply.

## Native rendering

- **iOS:** `WKWebView.underPageBackgroundColor`, which is one colour for
  both edges. bridgekit sets it to `top:` while the page is at its top and
  to `bottom:` while it is pulled past its bottom; in between, and for a
  colour it can't read, it is the page's background. iOS also shows it
  behind the title bar, so there `top:` shows before any pull: give it the
  colour the page starts with. `bottom:` shows there too, while the page is
  pulled up.
- **Android:** not registered, so the element does nothing.
