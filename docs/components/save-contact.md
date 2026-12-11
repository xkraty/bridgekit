# save-contact

Saves a contact to the phone's address book without a screen, unless the
phone already has its number: the customer just added in the app, so their
name shows when they call. For an app whose user turned that on;
[add-contact](add-contact.md) is the one that shows the card first and
needs no permission.

| Half | File |
|---|---|
| Rails | `Bridgekit::SaveContact` (`app/components/bridgekit/save_contact.rb`) |
| Web | `bridgekit--save-contact` (`app/javascript/bridgekit/controllers/save_contact_controller.js`) |
| iOS | `SaveContactComponent` (`ios/Sources/Bridgekit/SaveContactComponent.swift`) |
| Android | `SaveContactComponent` (`android/bridgekit/src/main/java/dev/bridgekit/SaveContactComponent.kt`) |

## Markup

On the page that follows creating the contact:

```erb
<%= render Bridgekit::SaveContact.new(contact: { given_name: "Rita Pérez", phone: "+34600123456" }) %>
```

It saves when it appears, and once: Turbo's cached copy of the page goes
without it.

Where the person turns it on, with no contact, to ask for permission:

```erb
<%= render Bridgekit::SaveContact.new(data: { controller: "switch",
      action: "bridgekit--save-contact:access->switch#set" }) do %>
  <%= button_tag "Save new customers to this phone", type: :button, data: Bridgekit::SaveContact.ask_data %>
<% end %>
```

| Option | Default | Meaning |
|---|---|---|
| `contact:` | none | [add-contact](add-contact.md)'s fields. Needs a `phone`, or it raises. Android leaves out `url`, `note` and `address`; iOS leaves out `note`. |
| `tag:` | `:div` | The element's tag. |
| `class:`, `data:`, … | | Passed to the element. |
| block | none | What the element holds. |

| Event | `detail` |
|---|---|
| `bridgekit--save-contact:result` | `{ status }`: `saved`; `exists` (the phone has the number); `cancelled` (the card, with limited access); `denied`; `unavailable`. A page the person has left hears nothing. |
| `bridgekit--save-contact:access` | `{ status }`: `authorized`, `limited` (iOS 18) or `denied`. |

## Permission

Saving never asks: without permission it answers `denied`. `ask` does, if
the phone can still ask.

- **iOS:** the one contacts permission covers reading and writing;
  `NSContactsUsageDescription` should say the app saves contacts too.
  With limited access the app can't see whether the phone has the number,
  so the system's new-contact card opens instead.
- **Android:** `READ_CONTACTS` and `WRITE_CONTACTS` in the app's manifest.

## Web fallback

None: the element is hidden in browsers and in app builds without the
component (`data-bridgekit-requires="save-contact"`).

## Messages

| Web → native | Data | The reply |
|---|---|---|
| `save` | add-contact's contact | `{ "status": "saved" }`, or `exists`, `cancelled`, `denied`, `unavailable` |
| `ask` | `{}` | `{ "status": "authorized" }`, or `limited`, `denied` |

## Native rendering

- **iOS:** `CNSaveRequest` into the default container; the number is looked
  for through the whole address book, however it's written, with or without
  the country's code.
- **Android:** a raw contact in the account the phone saves new contacts to;
  the number is looked for as the phone matches an incoming call
  (`PhoneLookup`).
