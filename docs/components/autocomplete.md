# autocomplete

A form field that picks one of many: a button that opens a sheet with a
search field and a list, and writes the choice into a hidden input. For lists
too long for a `<select>`: people, products, places.

| Half | File |
|---|---|
| Rails | `Bridgekit::Autocomplete` (`app/components/bridgekit/autocomplete.rb`) |
| Web | `bridgekit--autocomplete` (`app/javascript/bridgekit/controllers/autocomplete_controller.js`) |
| Web fallback | `bridgekit--autocomplete-web` (`app/javascript/bridgekit/controllers/autocomplete_web_controller.js`) |
| iOS | `AutocompleteComponent` (`ios/Sources/Bridgekit/AutocompleteComponent.swift`) |
| Android | `AutocompleteComponent`, `AutocompleteSheet` (`android/bridgekit/src/main/java/dev/bridgekit/`) |

## Markup

```erb
<%= render Bridgekit::Autocomplete.new(name: form.field_name(:invited_by_id),
      value: @contact.invited_by_id, text: @contact.invited_by&.name,
      url: people_path(format: :json), title: "Invited by", placeholder: "Search by name",
      none: "Nobody", blank: "—", class: "row") do |field| %>
  <span>Invited by</span>
  <%= field.text_tag class: "grey" %>
<% end %>
```

The block is the button's content, and `text_tag` the part of it that shows
the choice. Without a block the button is the choice alone.

| Option | Default | Meaning |
|---|---|---|
| `name:` | | The hidden input's name, which the form submits. |
| `title:` | | The sheet's title. |
| `url:` or `options:` | | Where the options come from (below). One of the two; else it raises. |
| `value:`, `text:` | | The choice the form starts with, and what the button shows for it. |
| `none:` | | The first row, which clears the field. Without it a choice can be changed but not cleared. |
| `blank:` | `none:` | What the button shows with nothing chosen. |
| `placeholder:` | `"Search"` | The search field's. |
| `empty:` | `"No results"` | Shown when nothing matches; `%{query}` in it is what was typed. |
| `error:` | `"Couldn’t load the list"` | Shown when `url:` can't be loaded. |
| `cancel:` | `"Cancel"` | The web sheet's button; the apps use the system's. |
| `delay:` | `250` | Milliseconds without typing before `url:` is asked. |
| `id:` | from `name:` | The hidden input's id. |

Other HTML attributes go on the button. `disabled: true` keeps the sheet shut.

A choice writes the input and dispatches bubbling `input` and `change` events
on it, as typing does, then `bridgekit--autocomplete:picked` with
`{ option }`. A sheet closed without a choice changes nothing, and nothing
else in the form is touched.

## Options

`url:` is asked with `q=` (empty when the sheet opens) by the page, so with
its session, and answers JSON: an array of options, or

```json
{ "options": [ { "value": 7, "title": "Rita Pérez", "subtitle": "Milano", "initials": "RP", "color": "#336699" } ],
  "note": "Type a name to find the rest." }
```

| Key | Meaning |
|---|---|
| `value`, `title` | Required; an option without them is left out. |
| `subtitle` | A second, smaller line. |
| `image` | A picture's URL, drawn round. The apps load it without the page's session. |
| `initials`, `color` | Drawn in a circle when there is no `image`; `color` as in [colours](colors.md). In browsers it must be a hex. |
| `icon`, `ios_icon`, `android_icon` | Drawn when there is neither, in the apps only: see [icons](icons.md). |

`note` is a line under the list, to say it was cut. Answer the first of them
for an empty `q`, and cap the list: nothing loads more on scroll.

`options:` takes the same array for a list the page already has. It is searched
in the page: every word, in the title or subtitle, whatever the accents.

## Web fallback

The same button opens a `<dialog>` with the same search and list: at the
bottom on a phone, in the middle on a wider screen. Arrow keys move through
the list, Escape closes. To match the app, set on `.bridgekit-autocomplete`:
`--bridgekit-autocomplete-background`, `-surface`, `-text`, `-muted`, `-line`
and `-accent`.

In an app build without the component, Android's Back button closes the
screen, not the dialog: it is part of the page.

## Messages

Web → native:

- `open` `{ "title": "Invited by", "placeholder": "Search by name", "value": "7" }`
- `results` `{ "query": "ri", "options": [ { "value": "7", "title": "Rita Pérez", "iosIcon": "person", "androidIcon": "ic_person" } ], "note": "…" }`:
  after `open`, and after each query. One for a query that is no longer the
  field's text is ignored. `note` stands in for the list when there are no options.
- `close`: the page went away under the sheet.

Native → web, as replies to `open`: `{ "status": "typing", "query": "ri" }` at
each change of the text, then one of `{ "status": "picked", "value": "7" }` or
`{ "status": "cancelled" }`.

## Native rendering

- **iOS:** a table under a `UISearchController`, in a sheet that opens at half
  height and drags to full, over a modal form too.
- **Android:** a Material bottom sheet that opens at 60% of the screen and
  drags to full height, or goes there when the search field is tapped. Back
  closes the sheet and leaves the form.
