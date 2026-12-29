# tabs

The app's tab bar, from Rails: up to five tabs, a different menu per state
(signed in, admin), or no tab bar at all, for a landing or sign-in page. A
new tab, title or order is a deploy, not an app release.

| Half | File |
|---|---|
| Rails | `Bridgekit::Tabs` (`app/components/bridgekit/tabs.rb`) |
| Web | `bridgekit--tabs` (`app/javascript/bridgekit/controllers/tabs_controller.js`) |
| iOS | `TabsComponent` and `BridgekitTabBarController` (`ios/Sources/Bridgekit/`) |
| Android | `TabsComponent` and `BridgekitTabs` (`android/bridgekit/src/main/java/dev/bridgekit/`) |

## Markup

Once, in the layout, so every page says the same menu:

```erb
<% if Current.user.nil? %>
  <%= render Bridgekit::Tabs.none %>
<% elsif admin_mode? %>
  <%= render Bridgekit::Tabs.new(:admin) do |tabs| %>
    <% tabs.with_tab title: "Users", href: admin_users_path, icon: "person.2" %>
    <% tabs.with_tab title: "Plans", href: admin_plans_path, icon: "creditcard" %>
  <% end %>
<% else %>
  <%= render Bridgekit::Tabs.new(:main) do |tabs| %>
    <% tabs.with_tab title: "Agenda", href: agenda_path, icon: "calendar" %>
    <% tabs.with_tab title: "Clients", href: people_path, icon: "person.2" %>
    <% tabs.with_tab title: "Settings", href: settings_path, icon: "gearshape" %>
  <% end %>
<% end %>
```

| Option | Default | Meaning |
|---|---|---|
| name | `:main` | The menu's name. Another name is another menu. `Tabs.none` has no tabs and no tab bar. |
| `with_tab title:` | required | The tab's label. |
| `with_tab href:` | required | The tab's first page, on the app's own site. |
| `with_tab icon:` | required | See [icons](#icons), or `ios_icon:` and `android_icon:`. |

A menu has one to five tabs. A page without the element leaves the tab bar
as it is.

## When it changes

- **The same menu:** nothing happens, so every page can say it.
- **The same name and addresses, other titles or icons:** they change in
  place, and the tabs keep their pages.
- **Another name, or other addresses:** every tab starts afresh at its first
  page. No page of the old menu stays open, so leaving admin mode leaves no
  admin page behind. The tab the current page belongs to is selected; a page
  that isn't a tab's first page (where someone was going when asked to sign
  in) opens on top of its tab, but the landing or sign-in page itself
  never does.

Only pages of the selected tab, its modals included, change the menu.

The phone keeps the last menu, so a launch shows its tabs at once, before
any page loads. The first launch has no tab bar until a page sends a menu.
If the session ended meanwhile, the sign-in page's `Tabs.none` takes the
bar away.

The first page after signing in loads twice: once as the sign-in's redirect,
once as the first page of its new tab. So a flash on that page may go
unseen.

## Signing in

If a path rule covers the page a sign-in redirects to, make it
`"presentation": "replace_root"`, not `"clear_all"`:

```json
{ "patterns": ["^/$"], "properties": { "presentation": "replace_root" } }
```

Without tabs the sign-in page is the only screen, and `clear_all` only goes
back to the first screen. On Android nothing would happen: the app would
stay on the sign-in page.

## Web fallback

None: the element is hidden and empty, and browsers keep the app's own
navigation. Hide that navigation in the apps with
`data-bridgekit-replaced-by="tabs"`.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `set` | `{ name, url, tabs: [{ title, url, iosIcon, androidIcon }] }` | On connect, on a cache restore, and when the menu changes. URLs are absolute; the outer `url` is the page's own. An empty `tabs` is no tab bar. |

No reply. A message with more than five tabs, or a tab on another site than
the page, is ignored.

## Native rendering

- **iOS:** the app makes `BridgekitTabBarController`, a
  `HotwireTabBarController`, its window's root:

  ```swift
  let tabs = BridgekitTabBarController(url: rootURL, navigatorDelegate: self)
  window?.rootViewController = tabs
  window?.makeKeyAndVisible()
  tabs.start()
  ```

  `url` is where the app opens while it has no tabs. `activeNavigator`
  routes a notification's or shortcut's page, as before. To hide the bar on
  pushed pages, `Hotwire.config.hideTabBarWhenPushed = true`. A tab's
  first page opens even when its path rule has `"presentation": "clear_all"`,
  `"pop"` or `"refresh"`, which on their own open no screen.
- **Android:** the activity shows `R.layout.bridgekit_tabs`, which has five
  slots and the bar, and starts a `BridgekitTabs`:

  ```kotlin
  class MainActivity : HotwireActivity() {
      private val tabs by lazy { BridgekitTabs(this, ROOT_URL, hideWhenPushed = true) }

      override fun navigatorConfigurations() = tabs.navigatorConfigurations

      override fun onCreate(savedInstanceState: Bundle?) {
          enableEdgeToEdge()
          super.onCreate(savedInstanceState)
          setContentView(R.layout.bridgekit_tabs)
          findViewById<View>(R.id.bridgekit_tabs_root).applyDefaultImeWindowInsets()
          tabs.start()
      }
  }
  ```

  `tabs.route(url)` opens a notification's or shortcut's page in the
  selected tab, once it can.

On both, a tab loads the first time it is selected. An app that builds its
tab bar itself keeps it: there `tabs` does nothing.

[tab-badge](tab-badge.md) counts the tabs of the current menu, and a new
menu starts without badges. Without a tab bar, [tab-action](tab-action.md)
is a [fab](fab.md).

## Icons

iOS takes any SF Symbol. Android has no such set, so bridgekit ships one
for tabs under the SF Symbols names, and one `icon:` works on both:

`bag`, `bell`, `book`, `bookmark`, `briefcase`, `bubble.left`, `building.2`, `calendar`, `camera`, `car`, `cart`, `chart.bar`, `checkmark.circle`, `clock`, `creditcard`, `doc.text`, `dumbbell`, `ellipsis`, `envelope`, `folder`, `fork.knife`, `gearshape`, `globe`, `graduationcap`, `heart`, `house`, `info.circle`, `key`, `list.bullet`, `lock`, `magnifyingglass`, `map`, `mappin`, `megaphone`, `message`, `music.note`, `person`, `person.2`, `person.crop.circle`, `phone`, `photo`, `play.circle`, `plus`, `qrcode`, `questionmark.circle`, `scissors`, `shield`, `sparkles`, `square.grid.2x2`, `star`, `tag`, `ticket`, `tray`, `wrench`.

They are Google's Material Symbols, drawn filled (`house.fill` is `house`).
A drawable of the app's with the name wins over the set. Any other icon is a
drawable the app ships, so it needs an app release: see [icons](icons.md).
