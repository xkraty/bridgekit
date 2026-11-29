// Pure helpers for the contacts controller. No imports, so test/javascript
// runs them under plain Node.

export const CONTACTS_STATUSES = [ "authorized", "limited", "denied" ]

// The contacts component's reply, made safe to draw: a known status, and
// only entries with a name and an array of phone strings. Anything unknown
// is a denial, so the page explains rather than shows an empty list.
export function contactsReply(data) {
  const status = CONTACTS_STATUSES.includes(data?.status) ? data.status : "denied"
  if (status === "denied") return { status, contacts: [] }

  const contacts = (Array.isArray(data.contacts) ? data.contacts : [])
    .filter(contact => typeof contact?.name === "string" && contact.name.trim() !== "")
    .map(contact => ({
      name: contact.name.trim(),
      phones: (Array.isArray(contact.phones) ? contact.phones : []).filter(phone => typeof phone === "string" && phone !== "")
    }))
  return { status, contacts }
}
