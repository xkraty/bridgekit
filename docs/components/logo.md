# logo

An image in place of the screen's native title, for screens whose title
adds nothing: a one-person agenda, the settings screen.

| Half | File |
|---|---|
| Rails | `Bridgekit::Logo` (`app/components/bridgekit/logo.rb`) |
| Web | `bridgekit--logo` (`app/javascript/bridgekit/controllers/logo_controller.js`) |
| iOS | `LogoComponent` (`ios/Sources/Bridgekit/LogoComponent.swift`) |
| Android | `LogoComponent` (`android/bridgekit/src/main/java/dev/bridgekit/LogoComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::Logo.new(light: image_url("logo.png"), dark: image_url("logo-dark.png"), label: "Example") %>
```

| Option | Default | Meaning |
|---|---|---|
| `light:` | required | The image's URL, for light mode. |
| `dark:` | `light:` | The image for dark mode. |
| `label:` | the screen's title | What VoiceOver and TalkBack read. |
| `class:`, `data:`, … | | Passed to the hidden element. |

Raster images only (PNG or JPEG): neither platform decodes SVG natively.
Draw them about 90 px tall (30 pt at 3×), with no padding. Relative URLs
are fine; the web half makes them absolute. Fingerprinted asset URLs
(`image_url`) change when the image does, which is all the caches need.

## Web fallback

Nothing is drawn on the web. The element is hidden and empty, and the
page's own `<title>` and heading show as they would without it. Hide a
heading only in the shells with `data-bridgekit-replaced-by="logo"`.

## title-menu, segments, nav-button

A logo doesn't combine with [title-menu](title-menu.md) or
[segments](segments.md): they take the title, and they win. While the page
has a `bridgekit--title-menu` or `bridgekit--segments` element, the logo's
`connect` isn't sent. Natively, a title view that isn't the logo's is never
replaced. [nav-button](nav-button.md)s sit beside it as usual.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ light, dark, label? }`, absolute URLs | On connect and on a cache restore, unless the page has a title-menu or segments. |
| `disconnect` | `{}` | The element left the page. |

No reply. Showing the same logo twice is a no-op. On Android the logo
doesn't outlive the page that sent it (see [title-menu](title-menu.md#messages)).

## Native rendering

The plain title stays until the image arrives, and stays for good if it
can't be loaded. Each URL is downloaded once and kept in memory for the
app's life. `disconnect` puts the plain title back.

- **iOS:** a `UIImageView` as `navigationItem.titleView`, 30 pt tall and as
  wide as the image's aspect ratio makes it, at most 200 pt (`scaleAspectFit`).
  The light and dark images share one `UIImageAsset`, so a theme switch
  swaps them with no reload. It is an accessibility element with the label
  and the header trait. Downloads go through `URLSession.shared`, whose
  cache can also keep the image on disk across launches, following the
  asset's cache headers.
- **Android:** an `ImageView` 30 dp tall (at most 200 dp wide) in the
  toolbar, where the title is: start-aligned, or centred when the
  `MaterialToolbar` centres its title. The title's own view is hidden
  meanwhile. Its `contentDescription` is the label. It shows the dark image
  when the configuration is night; a theme switch recreates the activity,
  so the page connects again and gets the other one. It downloads off the
  main thread with `HttpURLConnection`, into a 4 MB in-memory cache, with no
  new dependency.
