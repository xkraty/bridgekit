# contacts

Reads the phone's address book for the page, with the person's permission:
an "import your contacts" checklist. Read-only, and it draws nothing: the
list, the search, "select all" and the count are the page's own.

For one contact into one form, use [contact-picker](contact-picker.md): it
needs no permission at all.

| Half | File |
|---|---|
| Rails | `Bridgekit::Contacts` (`app/components/bridgekit/contacts.rb`) |
| Web | `bridgekit--contacts` (`app/javascript/bridgekit/controllers/contacts_controller.js`) |
| iOS | `ContactsComponent` (`ios/Sources/Bridgekit/ContactsComponent.swift`) |
| Android | `ContactsComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ContactsComponent.kt`) |

## Screenshots

Taken in a real app (in Spanish), on the iOS simulator and the Android emulator.

| iOS, limited access | Android |
|---|---|
| <img src="../images/contacts-ios.png" width="260" alt="A checklist of the shared contacts, with the Add more contacts row"> | <img src="../images/contacts-android.png" width="260" alt="A checklist of the phone's contacts on Android"> |

`more` on iOS 18–25, with limited access: the system picker, then the bigger list (iOS 26 opens Settings instead).

| The system picker | After sharing one more |
|---|---|
| <img src="../images/contacts-more-ios.png" width="260" alt="iOS's contact access picker"> | <img src="../images/contacts-more-result-ios.png" width="260" alt="The checklist with the newly shared contact"> |

## Markup

```erb
<%= render Bridgekit::Contacts.new(class: "group",
      data: { controller: "import",
              action: "bridgekit--contacts:loaded->import#show bridgekit--contacts:denied->import#explain" }) do %>
  <p class="hidden group-data-[bridgekit--contacts-status-value=loading]:block">Reading your contacts…</p>
  <div data-import-target="list"></div>
<% end %>
```

`Contacts.new` options:

| Option | Default | Meaning |
|---|---|---|
| `read:` | `true` | Read when the element connects, so opening the page is what asks for permission. `false` waits for a `bridgekit--contacts#read` action (a button). |
| `tag:` | `:div` | The element's tag. |
| `class:`, `data:`, `aria:`, … | | Passed to the element. A `data: { controller: }` is added to bridgekit's, not replaced. |

The block is the element's content.

### Asking for more contacts

With iOS 18's limited access the person shared only some contacts. A
`bridgekit--contacts#more` action lets them share more, then reads again (a
`loaded` event with the larger list):

- **iOS 18–25:** the system's contact access picker over the page; the read
  follows when it closes.
- **iOS 26 and later:** the app's page in Settings, where Contacts access can
  be changed; the read follows when the person comes back to the app. On
  iOS 26 devices the picker shows a blank sheet (its service quits as it
  opens), so bridgekit doesn't use it there until Apple fixes it.

Show the control only while the status is `limited`:

```erb
<button type="button" class="hidden group-data-[bridgekit--contacts-status-value=limited]:block"
        data-action="bridgekit--contacts#more">Add more contacts</button>
```

Placed inside the `Bridgekit::Contacts` element (an action reaches the
controller on its own element or a descendant). With full access, no
access, on iOS before 18 and on Android, `more` is simply a read.

## Events and status

On the element:

| Event | `detail` | When |
|---|---|---|
| `bridgekit--contacts:loaded` | `{ status: "authorized" \| "limited", contacts: [{ name, phones }] }` | The read worked. `contacts` may be empty. |
| `bridgekit--contacts:denied` | `{ status: "denied" }` | No access: refused now, refused before, or restricted. |

`data-bridgekit--contacts-status-value` is `loading` while the phone works
(and asks), then the reply's status, for CSS.

Each contact is `{ name, phones }`:

- **Only contacts with a name.** iOS: the full name as the phone formats it
  (which falls back to the company name, or a lone nickname, for a card
  without a person's name). Android: a structured name,
  nickname or organisation; Android's habit of naming a nameless contact by
  its phone or email is not a name.
- **`phones`** is every number once, the mobile one first (iOS: mobile or
  iPhone labels; Android: mobile or work mobile), then the rest in the
  card's order; empty for a contact with none. "Once" means the same
  digits; Android also merges a number held twice in different formats
  ("+34 600…" and "600…") through the provider's normalised form, iOS
  doesn't. Numbers are as the address book holds them: normalise them on
  the server.
- **Order:** the address book's own (iOS: the user's sort setting; Android:
  the device's sort key).

## Permission

Asked by the component on the first read, never at launch. The app must
declare it, or the read is `denied`:

- **iOS:** `NSContactsUsageDescription` in the app's `Info.plist`, saying
  why (for example "To choose which contacts to add as customers"). Without
  it iOS would end the app on the request; bridgekit answers `denied` and
  logs a fault instead. iOS asks once per install: after a refusal, or under
  Screen Time restrictions, every read is `denied` until the person changes
  it in Settings. With iOS 18's limited access ("share some contacts") the
  status is `limited` and `contacts` holds just those.
- **Android:** `<uses-permission android:name="android.permission.READ_CONTACTS" />`
  in the app's manifest. The component requests it at runtime. Android may
  ask again after one refusal; after the second, or "don't ask again", it
  refuses without a prompt and every read is `denied` until Settings.
  There is no limited access, so the status is never `limited`.

A `denied` page should say the phone doesn't allow it and point elsewhere
(the one-contact picker, typing), rather than ask again.

## Web fallback

None. `bridgekit.css` hides the element everywhere except under
`[data-bridge-components~="contacts"]`, and in browsers the controller
doesn't load. An entry point elsewhere (a link to the import page) can hide
the same way with `data-bridgekit-requires="contacts"`.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `read` | `{ metadata }` | The element connects (with `read: true`; not on a Turbo cache preview), or the `read` action runs. |
| `more` | `{ metadata }` | The `more` action runs. With limited access: the contact access picker (iOS 18–25) or the app's page in Settings (iOS 26+) first, then a read. Otherwise a read. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| that `read` or `more` message | `{ status: "authorized" \| "limited" \| "denied", contacts: [{ name, phones: [string] }] }` | Sets the status and dispatches `loaded` or `denied`. An unknown status is treated as `denied`. |

Each `read` gets a reply: reads that arrive while the Android prompt is up
all get its answer, and a provider error is an empty `authorized` list, not
a crash. A reply that lands after the element left the page is dropped (the
bridge removes its callback on disconnect). The address book is read off
the main thread.
