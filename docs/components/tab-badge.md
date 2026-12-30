# tab-badge

A badge on one of the app's native tabs, set from any page: "3" on the
Requests tab for the bookings waiting for an answer.

| Half | File |
|---|---|
| Rails | `Bridgekit::TabBadge` (`app/components/bridgekit/tab_badge.rb`) |
| Web | `bridgekit--tab-badge` (`app/javascript/bridgekit/controllers/tab_badge_controller.js`) |
| iOS | `TabBadgeComponent` (`ios/Sources/Bridgekit/TabBadgeComponent.swift`) |
| Android | `TabBadgeComponent` (`android/bridgekit/src/main/java/dev/bridgekit/TabBadgeComponent.kt`) |

## Markup

In the layout, so every page view brings the count up to date:

```erb
<%= render Bridgekit::TabBadge.new(tab: 1, value: Current.user.pending_bookings.count) %>
```

| Option | Default | Meaning |
|---|---|---|
| `tab:` | required | The tab's index, from 0, in the order the app declares its tabs, or the current [tabs](tabs.md) menu does. |
| `value:` | none | What the badge says. `nil`, `0` and `""` clear it. |

One element per tab. The badge belongs to the app, not the page: leaving
the page keeps it, and the next page that renders the element updates it.

## Web fallback

None: the element is hidden and empty.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `set` | `{ tab, value }` | On connect, on a cache restore, and when either changes. `value` `""` clears. |

No reply.

## Native rendering

- **iOS:** the tab bar controller holding the page's screen. On iOS 18+,
  when the app builds its tabs as `UITab`s, that tab's `badgeValue`; else
  the tab bar item's. A tab-action's tab comes after the app's, so the
  indexes don't move. Any text shows as it is.
- **Android:** the activity's bottom navigation (a Material
  `NavigationBarView`, which Hotwire Native's bottom navigation is): the
  Material badge of its `tab`-th menu item. A number shows as a number;
  other text shows as a dot, since Material 1.12's badge takes numbers.
