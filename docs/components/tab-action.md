# tab-action

The app's one special action as the round button iOS 26 draws apart,
trailing the floating tab bar, where Music and the App Store keep Search:
an assistant, a compose, a scan. Where the phone can't draw that button it
is a [fab](fab.md).

| Half | File |
|---|---|
| Rails | `Bridgekit::TabAction` (`app/components/bridgekit/tab_action.rb`) |
| Web | `bridgekit--tab-action` (`app/javascript/bridgekit/controllers/tab_action_controller.js`) |
| iOS | `TabActionComponent` (`ios/Sources/Bridgekit/TabActionComponent.swift`) |
| Android | `FabComponent`, registered as `tab-action` (`android/bridgekit/src/main/java/dev/bridgekit/FabComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::TabAction.new(title: "Assistant", icon: "sparkles", href: assistant_path, class: "assistant-button") %>
<%= render Bridgekit::TabAction.new(title: "Assistant", icon: "assistant-mark", href: assistant_path,
                                    ios_tint: "BrandYellow", ios_icon_size: 30) %>
```

| Option | Default | Meaning |
|---|---|---|
| `title:` | required | The accessibility label, and the web label unless a block is given. |
| `icon:` | required | The button's icon (see [icons](icons.md)), or `ios_icon:` and `android_icon:`. |
| `href:` / `click:` | | Where it goes, or the CSS selector of an element it clicks. Exactly one. |
| `ios_tint:` | none | A colour in the app's asset catalog (a colour set, so it can differ by day and night). The icon is drawn in it as is, instead of in the tab bar's tint. Ignored by the fab. |
| `ios_icon_size:` | the icon's own | The icon's height in points on the round button, for a mark bigger than a tab's icon. Ignored by the fab. |
| `action:` | none | The link's Turbo action. |
| `class:`, `data:`, … | | Passed to the link or button. |

Render it on the pages whose tab bar should carry the button: the tab
roots, say, from the layout. The app's labels are its own; bridgekit has
no copy of its own here.

## Web fallback

The link (or button) is the action in browsers, styled by the app. Its
wrapper is `display: contents`, so it lays out as if it stood alone.
`bridgekit.css` hides it in a shell with `tab-action`, whichever way the
shell draws it, so the server renders the same page for every client.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ title, iosIcon?, androidIcon?, iosTint?, iosIconSize?, url? }` | On connect, on a cache restore, and after a change to the item's `data-bridge-*` attributes. `url` is the link's, absolute. |
| `disconnect` | `{}` | The element left the page. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{}` | Clicks the link or button. |

## Native rendering

- **iOS 26, on a screen that shows the tab bar:** a `UISearchTab`
  appended to the tab bar controller's `tabs`, which iOS draws as a round
  button apart from the bar. It is never selected: a tap replies to the
  page on top of the selected tab, which clicks its link.

  One button serves all the tabs: it shows while the screen on top of any
  tab asks for it, the page that started asking last sets its look (a
  page asking again keeps its place), and it goes when none asks. So it also
  shows on a tab whose page didn't ask; there a tap routes the last `url`
  through the tab bar controller (a `HotwireTabBarController` routes it in
  the selected tab, presented as the path configuration says), and a
  `click:` button, having no url, does nothing. A new `url` alone keeps the
  tab as it is.

  It follows the pages' messages: a page asks on connect and again on a
  Turbo cache restore, so going back to a screen brings the button back.
  `HotwireTabBarController.load(_:)` replaces the tabs, the button with
  them; the new tabs' pages ask again and it comes back. To see the tap
  first, bridgekit puts itself in front of the tab bar controller's
  `delegate` and forwards every other call to it, so the app keeps its own
  delegate (and a `HotwireTabBarController` keeps being its own); when no
  page asks any more it hands the delegate back.

  It takes the search tab's place: an app with its own `UISearchTab` can't
  use it. It needs a tab bar built from `UITab`s, as
  `HotwireTabBarController` builds it on iOS 18 and later.
- **iOS before 26, a screen without a tab bar, or one pushed with the tab
  bar hidden** (`Hotwire.config.hideTabBarWhenPushed`): the
  [fab](fab.md#native-rendering), on that screen.
- **Android:** the [fab](fab.md#native-rendering). Android has no round
  button beside its bottom navigation.

Render one per page, and not beside a `Bridgekit::Fab`: where both fall
back to a floating button, the page would have two.
