# section-index

The strip of letters down the side of a long list, like the one in iOS
Contacts: tap a letter to jump to its section, drag along the strip to scrub
through them. In the apps each letter plays a selection haptic.

| Half | File |
|---|---|
| Rails | `Bridgekit::SectionIndex` (`app/components/bridgekit/section_index.rb`) |
| Web | `bridgekit--section-index` (`app/javascript/bridgekit/controllers/section_index_controller.js`) |
| iOS | Nothing of its own: the [haptic](haptic.md) component plays the tick |
| Android | Nothing of its own: the [haptic](haptic.md) component plays the tick |

It is a web control in every client, browsers included. The list is the
page's own HTML, so there is no native list to put an index on. What the
apps add is the haptic.

## Markup

```erb
<% people.group_by(&:letter).each do |letter, group| %>
  <section id="people-<%= letter.downcase %>" class="scroll-mt-4"> … </section>
<% end %>

<%= render Bridgekit::SectionIndex.new(label: "Jump to a letter", class: "letters") do |index| %>
  <% ("A".."Z").each do |letter| %>
    <% index.with_entry title: letter, href: ("#people-#{letter.downcase}" if letters.include?(letter)) %>
  <% end %>
  <% index.with_entry title: "#", href: "#people-other", label: "Other" %>
<% end %>
```

`SectionIndex.new` options:

| Option | Default | Meaning |
|---|---|---|
| `label:` | required | The `<nav>`'s `aria-label`. |
| `haptic:` | `:selection` | The [haptic](haptic.md) type each jump plays in the apps, or `nil` for none. |
| `class:`, `data:`, `aria:`, … | | Passed to the `<nav>`. A `data: { controller: }` is added to bridgekit's, not replaced. |

`with_entry` options:

| Option | Default | Meaning |
|---|---|---|
| `title:` | required | The text shown, usually one letter. |
| `href:` | none | The section's `#id`. Without it the entry is a dimmed placeholder: an `aria-hidden` `<span>` that keeps the strip's shape. |
| `label:` | the title | The entry's accessible name, e.g. "Other" for "#". |
| `class:`, `data:`, … | | Passed to the link or span. |

Nothing renders when no entry has an `href:`. Keep the full alphabet even
when some letters are empty: the strip keeps its shape, the finger learns
where letters are, and scrubbing over an empty one lands on the nearest
live one (the closest before it, else after).

## Behaviour

- **Tap** a letter: the page scrolls its section to the top, with no
  `#hash` history entry, so Back still leaves the screen. Give the sections
  a `scroll-margin-top` to clear a sticky header or the safe area. Leave
  `scroll-behavior` at `auto` on the page: a smooth scroll lags behind a
  scrubbing finger.
- **Drag** along the strip: the entry under the finger is worked out from
  its height (letters are spread evenly, so the gaps count too), and each new
  one jumps. Dragging past either end keeps the first or last.
- **Keyboard**: the live letters are links, so Tab reaches them and Enter
  jumps and moves focus to the section. Screen readers hear only the live
  letters. Render the strip after the list, so the rows come first.
- **No JavaScript**: the links still jump, as plain anchors.

Each jump dispatches `bridgekit--section-index:change` on the `<nav>`, with
`{ title, target }` (the section element). The component wires it to the
haptic; an app can listen too.

## Styling

The look and the placement are the app's. bridgekit only sets
`touch-action: none` and turns off text selection and iOS's link callout on
the strip, so a drag scrubs instead of scrolling the page. Something like:

```css
.letters {
  position: fixed;
  inset-inline-end: env(safe-area-inset-right);
  inset-block: calc(env(safe-area-inset-top) + 8px) calc(env(safe-area-inset-bottom) + 96px);
  display: flex;
  flex-direction: column;
  justify-content: center;
  width: 44px;                 /* a comfortable target, wider than the letters */
  font-size: 11px;
  font-weight: 600;
  text-align: end;
}
.letters > * { padding-inline-end: 4px; line-height: 1.5; }
.letters > span { opacity: 0.35; }
```

Hide it while the list is filtered by a search, and when the list is short
enough not to need it.

## Messages

None of its own. In the apps the haptic component sends
`play { type: "selection" }` on each jump.
