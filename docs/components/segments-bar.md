# segments-bar

The sections of one thing (a contact's Profile / History / Purchases) in a
bar right under the title. The title stays; [segments](segments.md) takes its
place instead, for a screen whose title adds nothing.

| Half | File |
|---|---|
| Rails | `Bridgekit::SegmentsBar` (`app/components/bridgekit/segments_bar.rb`) |
| Web | `bridgekit--segments-bar` (`app/javascript/bridgekit/controllers/segments_bar_controller.js`) |
| iOS | `SegmentsBarComponent` (`ios/Sources/Bridgekit/SegmentsBarComponent.swift`) |
| Android | `SegmentsBarComponent` (`android/bridgekit/src/main/java/dev/bridgekit/SegmentsBarComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::SegmentsBar.new(label: "Contact", frame: "section") do |segments| %>
  <% segments.with_item title: "Profile", href: contact_path(@contact), selected: @section == "profile" %>
  <% segments.with_item title: "History", href: contact_path(@contact, section: "history"), selected: @section == "history" %>
<% end %>

<%= turbo_frame_tag "section" do %>
  <%= render "contacts/#{@section}" %>
<% end %>
```

The options are [segments'](segments.md#markup), `frame:` included, and
`frame:` is what you want here: without it, switching is a visit, which the
apps answer with a new screen. **At most 5 items**; keep titles to a word or
two, a phone's width is shared among them. Each section starts at its top;
segments' views keep the scroll position instead. `swipe: true` also switches
by [swiping](segments.md#swiping).

It goes with a title, a [logo](logo.md), a [title-menu](title-menu.md) or a
[subtitle](subtitle.md), which all stay above it.

## Web fallback

The `<nav>` of links, as for segments: in browsers, and in app builds from
before 0.14.0, which don't have the component. Style the selected item with
`aria-[current=page]:` in Tailwind, and make it `sticky` if it should stay.

## Messages

[segments'](segments.md#messages), under the component name `segments-bar`.
The `ShownPage` check on Android looks for a `bridgekit--segments-bar`
element.

## Native rendering

- **iOS:** a `UISegmentedControl` as wide as the screen's margins (at most
  560 pt) on a 48 pt bar under the navigation bar. The bar is on the screen's
  own view and adds its height to `additionalSafeAreaInsets.top`, so the page
  starts under it and scrolls behind it. It has the
  screen's background and reaches up behind the navigation bar, which would
  otherwise get iOS 26's lighter tint.
- **Android:** a `TabLayout` (fixed, filling the width) after the toolbar in
  its `AppBarLayout`, so the page starts under it. Any vertical
  `LinearLayout` around the toolbar works; with neither, nothing is drawn and
  a warning is logged. Needs a Material Components or Material 3 app theme.

When only the selection changes (a `frame:` switch), the control stays and
moves its selection.
