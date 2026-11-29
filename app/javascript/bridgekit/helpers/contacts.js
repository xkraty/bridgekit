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

    const input = find(scope, selector) ?? find(root, selector)
    if (!input) continue

    input.value = value
    for (const type of [ "input", "change" ]) input.dispatchEvent(new Event(type, { bubbles: true }))
    written.push(input)
  }
  return written
}

// querySelector, with a bad selector skipped (and logged) rather than
// stopping the rest of the fill.
function find(scope, selector) {
  try {
    return scope?.querySelector(selector) ?? null
  } catch (error) {
    console.error(`bridgekit: contact-picker field selector ${JSON.stringify(selector)} is invalid`, error)
    return null
  }
}

// The fields to ask the native picker for: the known ones the page maps.
export function requestedFields(fields) {
  return CONTACT_FIELDS.filter(field => field in fields)
}
