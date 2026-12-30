# segments

Up to three segmented buttons at the top of the screen, for switching between
views of the same thing (Day / Week). They take the title's place; to keep it,
see [segments-bar](segments-bar.md).

| Half | File |
|---|---|
| Rails | `Bridgekit::Segments` (`app/components/bridgekit/segments.rb`) |
| Web | `bridgekit--segments` (`app/javascript/bridgekit/controllers/segments_controller.js`) |
| iOS | `SegmentsComponent` (`ios/Sources/Bridgekit/SegmentsComponent.swift`) |
| Android | `SegmentsComponent` (`android/bridgekit/src/main/java/dev/bridgekit/SegmentsComponent.kt`) |

## Screenshots

Taken in a real app (in Spanish), on the iOS simulator and the Android emulator.

| iOS | Android |
|---|---|
| <img src="../images/segments-ios.png" width="260" alt="Three segments as the title on iOS"> | <img src="../images/segments-android.png" width="260" alt="Three toggle buttons as the title on Android"> |

## Markup

```erb
<%= render Bridgekit::Segments.new(label: "View") do |segments| %>
  <% segments.with_item title: "Day", href: day_path(@date), selected: true %>
  <% segments.with_item title: "Week", href: week_path(@date) %>
<% end %>
```

Same options as [title-menu](title-menu.md), except:

- **No `action:` or `placement:`.** Segments are always the title. Every
  `href:` item is rendered with `data-turbo-action="replace"`: switching replaces the history entry, so the
  back button leaves the screen instead of walking back through the segments.
- **`frame:`** names a `<turbo-frame>` on the page. Switching then loads only
  that frame from the item's `href:`, so the screen, its scroll position and
  the native control stay put. In the app, a full visit would replace the
  screen. The items get `data-turbo-frame` and no Turbo action, because a
  Turbo action would promote the frame load to a full visit. The web half
  selects the tapped item and replaces the URL with its `href:` itself, so a
  refresh or a return to the screen shows the same segment.
- **`swipe: true`**, with `frame:`, also switches by swiping. See
  [Swiping](#swiping).
- **No `destructive:`** (it is not sent).
- **At most 3 items.** A fourth raises `ArgumentError` when rendering; the web
  half sends only the first three, and the native halves show only three.
- `title:` (default: the selected item's) is the control's accessibility
  label, and on Android the toolbar title kept for TalkBack while hidden.

```erb
<%= render Bridgekit::Segments.new(label: "View", frame: "calendar") do |segments| %>
  <% segments.with_item title: "Day", href: calendar_path(view: "day"), selected: @view == "day" %>
  <% segments.with_item title: "Week", href: calendar_path(view: "week"), selected: @view == "week" %>
<% end %>

<%= turbo_frame_tag "calendar" do %>
  <%= render "calendar/#{@view}" %>
<% end %>
```

## Swiping

`swipe: true` lets a sideways swipe on the frame, or on the blank page around
it, do what a tap on the next or previous segment does. It is off by default,
for these and for [segments-bar](segments-bar.md); it needs `frame:`.

- The frame follows the finger. Past a third of its width, or on a flick, the
  segment on that side is selected and its content comes in; short of that it
  goes back. After the last segment it resists.
- **Back:** on iOS 26 a swipe to the right anywhere goes back. On the first
  segment it still does. On the others it goes to the segment before, and only
  a drag from the left edge goes back. This is [swipe](swipe.md#native)'s
  `swipe-gesture`, already in app builds that have that component; an older
  build goes back instead. Android's back gesture is the edge's only.
- **In a modal** it works the same. A sheet closes with a drag down, which
  stays its own.
- Fields, anything in the frame that scrolls sideways, and a
  [swipe](swipe.md) row keep their own drags. Add `data-swipe="off"` to
  anything else that should. Leave `swipe:` off where the frame's whole
  content is swiped already, like a calendar's days.
- It is all in the page (`bridgekit--segments-swipe`), so turning it on needs
  no app release, and it works on touch screens in browsers. With reduced
  motion nothing slides. The segments themselves stay for keyboards and screen
  readers.

## Messages

Web → native:

| Event | Data |
|---|---|
| `connect` | `{ title: string \| null, items: [{ title, iosIcon?, androidIcon?, selected }] }` (≤ 3 items), sent like title-menu's |
| `disconnect` | `{}` |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{ index: number }` | Clicks the item at `index`. |

Segments don't outlive the page that sent them either: on Android a page
that goes without `disconnect` loses them after the screen's next visit, by
the same check as [title-menu's](title-menu.md#messages), looking for a
`bridgekit--segments` element.

## Native rendering

- **iOS:** a `UISegmentedControl` as `navigationItem.titleView`. A segment
  with an icon shows the icon, with its title as the VoiceOver label. No
  selected item means no selected segment.
- **Android:** a `MaterialButtonToggleGroup` (outlined buttons, single
  selection) centred in the toolbar, the toolbar's own title view hidden
  meanwhile. Needs a Material Components or Material 3 app theme.

The tapped segment shows as selected at once; the visit that follows renders
the new screen with its own segments. With `frame:` there is no new screen:
the web half marks the tapped item selected and resends the control.
