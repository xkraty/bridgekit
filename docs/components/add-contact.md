# add-contact

A link that offers to save a person or a business to the phone's address
book: the system's new-contact card, filled in, which the person can edit
before saving. A client's card, a venue, a support line.

| Half | File |
|---|---|
| Rails | `Bridgekit::AddContact` (`app/components/bridgekit/add_contact.rb`) |
| Web | `bridgekit--add-contact` (`app/javascript/bridgekit/controllers/add_contact_controller.js`) |
| iOS | `AddContactComponent` (`ios/Sources/Bridgekit/AddContactComponent.swift`) |
| Android | `AddContactComponent` (`android/bridgekit/src/main/java/dev/bridgekit/AddContactComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::AddContact.new(label: "Add to contacts", class: "btn",
      contact: { given_name: @client.first_name, family_name: @client.last_name,
                 phone: @client.phone, email: @client.email,
                 address: { street: @client.street, city: @client.city, postal_code: @client.zip } }) %>
```

| Option | Default | Meaning |
|---|---|---|
| `contact:` | required | Any of `given_name`, `family_name`, `organization`, `job_title`, `phone` and `email` (a string or an array), `url`, `note`, and `address` (a hash of `street`, `city`, `postal_code`, `region`, `country`). Blanks are left out; an unknown key raises. |
| `label:` | | The link's text; a block is its content instead. |
| `filename:` | the name, parameterized | The vCard's file name in browsers. |
| `class:`, `data:`, … | | Passed to the `<a>`. |

`bridgekit--add-contact:result` fires with `detail: { status }`: `saved`,
`cancelled` or `unavailable`. With only an `organization`, the card is a
company's.

## Web fallback

The link downloads the same contact as a vCard 3.0 (`.vcf`), which
desktop and phone address books open.

## Messages

Web → native: `add` with the contact in camelCase:

```json
{ "givenName": "Rita", "familyName": "Pérez", "phones": ["+34 600 12 34 56"], "emails": ["rita@example.com"],
  "address": { "street": "Calle Mayor 1", "city": "Las Palmas", "postalCode": "35001" } }
```

Native → web, the reply: `{ "status": "saved" }`.

## Native rendering

- **iOS:** `CNContactViewController(forNewContact:)`, the system's own
  card, so no Contacts permission or usage description is needed. `note`
  is not written: iOS needs a special entitlement for notes.
- **Android:** `ContactsContract.Intents.Insert`, the contacts app's new-contact screen: no contacts permission. Up to three phones and three emails; the URL goes into the note. Some contacts apps report a save as `cancelled`.
