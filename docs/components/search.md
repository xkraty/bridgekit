# search

A native search bar in the navigation bar, like Contacts' or Mail's, that
drives the page's own search form. The web keeps doing the searching: the
bar types into the form's field and submits it as you type.

Based on the search component of
[joemasilotti/bridge-components](https://github.com/joemasilotti/bridge-components),
which reports the text for the page to filter itself; this one also
submits a server-side search form, and keeps the form as the web fallback.

| Half | File |
|---|---|
| Rails | `Bridgekit::Search` (`app/components/bridgekit/search.rb`) |
| Web | `bridgekit--search` (`app/javascript/bridgekit/controllers/search_controller.js`) |
| iOS | `SearchComponent` (`ios/Sources/Bridgekit/SearchComponent.swift`) |
| Android | `SearchComponent` (`android/bridgekit/src/main/java/dev/bridgekit/SearchComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::Search.new(frame: "people") do %>
  <%= form_with url: people_path, method: :get, role: "search" do |f| %>
    <%= f.label :q, "Name or phone", class: "sr-only" %>
    <%= f.search_field :q, value: @query, placeholder: "Name or phone" %>
  <% end %>
<% end %>

<%= turbo_frame_tag "people", target: "_top" do %>
  <%# …the results for @query… %>
<% end %>
```

| Option | Default | Meaning |
|---|---|---|
| block | required | The search form, a GET form. The bar drives its first search field (else its first visible field), and takes the field's `placeholder`. |
| `frame:` | none | The id of a `<turbo-frame>` holding the results. Each search loads the form's URL into it, so the screen and its bar stay. |
| `delay:` | `300` | Milliseconds the bar waits after the last keystroke before searching. The keyboard's Search key searches at once. |
| `placement:` | `:title` | `:toolbar` puts a search button in the bottom toolbar instead, which opens into the field: on an iPhone with iOS 26, on a screen without a tab bar. Everywhere else the search is where it always is. |
| `class:`, `data:`, … | | Passed to the wrapper. |

The placeholder is the field's, so the app's words; bridgekit has no copy
of its own here.

**Give it `frame:`** when the server searches. Without it each search
submits the form, which is a visit: in the apps, a new screen per search.
The frame takes `target: "_top"` so the result links still open screens,
and no `data-turbo-action`: a frame that changes the URL is a visit to the
apps too. The URL keeps the query the page loaded with; a search in the
apps doesn't change it, so a pull to refresh shows everyone again and
clears the bar.

To search without the server, listen for `bridgekit--search:query`
(`event.detail.query`) and call `preventDefault()`: the form isn't
submitted, and the page filters what it has.

## Web fallback

The form is the search in browsers, and in an app without the component. Its wrapper is `display: contents`, so it lays out as
if the form stood alone. In a shell with the component the wrapper is
hidden, and the form stays in the page: it is what the bar fills and
submits.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ query, placeholder?, placement? }` | On connect and on a cache restore: the field's value and placeholder. `placement` is `"toolbar"` or left out; an unknown one is the title. |
| `disconnect` | `{}` | The element left the page. |

Native → web, as the reply to `connect`:

| Data | When |
|---|---|
| `{ query }` | The bar's text changed: a keystroke, the clear button, Cancel (`""`). Sent once per change. |
| `{ query, submit: true }` | The keyboard's Search key. |

The web writes `query` into the field and, `delay` ms after the last reply
(at once with `submit`), dispatches `bridgekit--search:query` with
`{ query }`. Unless that is cancelled, it loads the form's URL into
`frame`, or submits the form.

## Native rendering

- **iOS:** a `UISearchController` on the screen's navigation item, stacked
  under the title (`preferredSearchBarPlacement = .stacked`, iOS 16+) and
  kept while scrolling. It doesn't dim the page while searching, so the
  results can be tapped, and turns off autocorrection, which fights names
  and phone numbers. The page's query becomes the bar's text on `connect`
  without being sent back. The same screen keeps its bar across reloads;
  `disconnect` removes it only if it is still bridgekit's.
  With `placement: :toolbar` it is iOS 26's `.integratedButton`: a round
  search button at the trailing end of the navigation controller's toolbar,
  after a [toolbar](toolbar.md)'s own buttons if the screen has them. It
  needs the tab bar hidden (`Hotwire.config.hideTabBarWhenPushed = true`
  for pushed screens, or a modal); with a tab bar showing, on an iPad and
  before iOS 26, the bar is under the title.
- **Android:** a collapsible `SearchView` action in the toolbar, open
  from the start when the page has a query. The keyboard's Search key
  submits; closing the field clears the search, as iOS's Cancel does. The
  page's query becomes the field's text without being sent back, and the
  action goes with the page that asked for it. It is a button that opens
  the field already, so `placement:` changes nothing here.
