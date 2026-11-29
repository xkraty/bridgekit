# contact-picker

A button that opens the system contact picker and fills form fields with the
contact picked: a new-customer form, an invitation.

| Half | File |
|---|---|
| Rails | `Bridgekit::ContactPicker` (`app/components/bridgekit/contact_picker.rb`) |
| Web | `bridgekit--contact-picker` (`app/javascript/bridgekit/controllers/contact_picker_controller.js`) |
| iOS | `ContactPickerComponent` (`ios/Sources/Bridgekit/ContactPickerComponent.swift`) |
| Android | `ContactPickerComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ContactPickerComponent.kt`) |

## Screenshots

Taken in a real app (in Spanish), on the iOS simulator and the Android emulator.

| iOS: the system picker | iOS: the fields filled |
|---|---|
| <img src="../images/contact-picker-ios.png" width="260" alt="The system contact picker on iOS"> | <img src="../images/contact-picker-filled-ios.png" width="260" alt="The name and phone fields filled from the picked contact"> |

Android's picker is the Contacts app's own screen, which Android keeps out of screenshots.

## Markup

```erb
<%= form_with model: @customer do |form| %>
  <%= render Bridgekit::ContactPicker.new(label: "Pick from my contacts", class: "btn",
        fields: { name: "#customer_name", phone: "#customer_phone", email: "#customer_email" }) %>

  <%= form.text_field :name %>
  <%= form.telephone_field :phone %>
  <%= form.email_field :email %>
<% end %>
```

`ContactPicker.new` options:

| Option | Default | Meaning |
|---|---|---|
| `fields:` | required | Which contact field goes into which input: a CSS selector for each of `name`, `given_name`, `family_name`, `phone`, `email`. At least one; an unknown field raises. |
| `label:` | | The button's text. A block, if given, is the content instead (an icon and a label). |
| `class:`, `data:`, `aria:`, … | | Passed to the `<button>`. A `data: { controller:, action: }` is added to bridgekit's, not replaced. |

Selectors are looked up inside the button's form first, then in the whole
page.

## Filling

The reply carries only the fields the page asked for, and only those the
contact has. Each one is written into its input, which then gets bubbling
`input` and `change` events, so the form's own Stimulus controllers and
validations notice. A field the contact has nothing for keeps what was
typed. After filling, the button dispatches
`bridgekit--contact-picker:picked` with `detail: { contact }`.

Phone numbers come as the address book has them (`+34 600 12 34 56`,
`600123456`): normalise them on the server.

## Several phones or emails

- **iOS:** when the page asks for a phone and the contact has more than
  one, the picker opens the contact's card, showing only its phone numbers,
  and the person taps one. The email is then the contact's first. With no phone asked for, the same goes for emails. A phone nobody
  chose is the mobile (or iPhone) one, else the first.
- **Android:** with a phone asked for, the system picker lists phone
  numbers, each under its contact, so the person picks the number itself.
  With an email and no phone, it lists email addresses; with neither, it
  lists contacts.

## Permissions

Neither platform asks for contacts permission:

- **iOS:** `CNContactPickerViewController` runs outside the app and hands
  back only what was picked. No `NSContactsUsageDescription`.
- **Android:** `ACTION_PICK`, which grants a temporary read of the one row
  picked (a phone number, an email, or a contact) with its contact's display
  name. No `READ_CONTACTS`. What lies beyond that row (the email when a
  phone was picked, the given and family names) is read only if the app
  already holds `READ_CONTACTS`, and left out otherwise. So on Android,
  without that permission, the page gets `name` plus one of `phone` or
  `email`; a form that needs `given_name`/`family_name` should also map
  `name`.

## Web fallback

None: there is no web contact picker worth using. `bridgekit.css` hides
the button everywhere except under `[data-bridge-components~="contact-picker"]`
(the shell registered the component), and in browsers the controller
doesn't load. The form must work by typing.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `pick` | `{ fields: ["name", "givenName", "familyName", "phone", "email"], metadata }` | The button is tapped. Only the fields the page maps, in that order. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| that `pick` message | `{ name?, givenName?, familyName?, phone?, email? }` | Fills the mapped inputs and dispatches `picked`. |

No reply on cancel. One picker at a time: a tap while one is open is
ignored.
