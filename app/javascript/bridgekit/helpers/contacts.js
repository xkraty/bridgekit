// Pure helpers for the contact-picker controller. No imports, so
// test/javascript runs them under plain Node.

// The contact fields a page can ask for, in the names the messages use.
export const CONTACT_FIELDS = [ "name", "givenName", "familyName", "phone", "email" ]

// Writes the picked contact into the inputs `fields` names ({ phone:
// "#customer_phone", … }), looked up inside `scope` first, then `root`. A
// field the contact has no value for is left as it was. Each input written
// gets bubbling "input" and "change" events, so the form's own controllers
// and validations notice. Returns the inputs written.
export function fillFields(fields, contact, { scope, root = scope }) {
  const written = []
  for (const [ field, selector ] of Object.entries(fields)) {
    const value = contact?.[field]
    if (typeof value !== "string" || value === "") continue

    const input = scope?.querySelector(selector) ?? root?.querySelector(selector)
    if (!input) continue

    input.value = value
    for (const type of [ "input", "change" ]) input.dispatchEvent(new Event(type, { bubbles: true }))
    written.push(input)
  }
  return written
}

// The fields to ask the native picker for: the known ones the page maps.
export function requestedFields(fields) {
  return CONTACT_FIELDS.filter(field => field in fields)
}
