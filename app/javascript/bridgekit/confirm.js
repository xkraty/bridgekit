// The web half of the "confirm" bridge component: every data-turbo-confirm
// becomes a native dialog, with no markup of its own. Native halves:
// ios/Sources/Bridgekit/ConfirmComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ConfirmComponent.kt.
// Contract in docs/components/confirm.md.
//
// Web → native:
//   "show" { title, description?, confirm?, cancel?, destructive, metadata }
// Native → web, as the reply to "show":
//   { confirmed }  true for the confirm button, false for cancel or a dismissal
//
// installConfirm() takes over Turbo's confirm hook, and decides on every
// call: in a shell that registered "confirm" the native dialog answers; in a
// browser, or a shell without it, the hook Turbo had before answers (its
// window.confirm, or the app's own). No imports, so test/javascript runs it
// under plain Node.

export const COMPONENT = "confirm"

// The options an element can carry beside data-turbo-confirm, and the meta
// tags that set the page's defaults for the two labels.
const ATTRIBUTES = {
  description: "data-turbo-confirm-description",
  confirm: "data-turbo-confirm-button",
  cancel: "data-turbo-confirm-cancel",
  destructive: "data-turbo-confirm-destructive"
}
const DEFAULTS = { confirm: "bridgekit:confirm-button", cancel: "bridgekit:confirm-cancel" }

let installed = false

// Called once by registerBridgekit. Safe to call again.
export function installConfirm({ turbo = globalThis.Turbo, root = globalThis.document } = {}) {
  if (installed || !turbo || !root) return false
  installed = true

  const forms = turbo.config?.forms
  const previous = forms ? forms.confirm : null
  const fallback = typeof previous === "function" ? previous : message => Promise.resolve(globalThis.confirm(message))
  const links = rememberLinks(root)
  const method = confirmMethod({ fallback, root, sourceLink: links.sourceFor })

  if (forms) forms.confirm = method
  else turbo.setConfirmMethod(method)
  return true
}

// Turbo's confirm hook: (message, form, submitter) → Promise<boolean>.
export function confirmMethod({ fallback, root, sourceLink = () => null, bridge = () => globalThis.HotwireNative?.web }) {
  return (message, form, submitter) => {
    const web = bridge()
    if (!web?.supportsComponent(COMPONENT)) return fallback(message, form, submitter)

    const elements = [ submitter, sourceLink(form, message), form ].filter(Boolean)
    // supportsComponent means the adapter is set, so send delivers now and
    // the native side answers every "show".
    return new Promise(resolve => {
      web.send({
        component: COMPONENT,
        event: "show",
        data: { ...confirmPayload(message, elements, root), metadata: { url: globalThis.location?.href } },
        callback: ({ data }) => resolve(data?.confirmed === true)
      })
    })
  }
}

// What the native dialog gets. Each option comes from the first element that
// carries it (the submitter, the link Turbo turned into a form, the form),
// the two labels then from the page's meta tags. Labels nobody set are left
// out, and the native side uses the platform's own "OK" and "Cancel".
export function confirmPayload(message, elements, root) {
  const read = name => elements.map(element => element.getAttribute(name)).find(value => typeof value === "string")
  const payload = { title: message, destructive: isTrue(read(ATTRIBUTES.destructive)) }

  const description = read(ATTRIBUTES.description)
  if (description) payload.description = description
  for (const label of [ "confirm", "cancel" ]) {
    const value = read(ATTRIBUTES[label]) || meta(root, DEFAULTS[label])
    if (value) payload[label] = value
  }
  return payload
}

// Turbo copies only data-turbo-confirm from a data-turbo-method link onto the
// hidden form it submits, so the link's other options would be lost. The
// last such link clicked is remembered, and handed back for the form it made.
function rememberLinks(root) {
  let last = null
  root.addEventListener("click", event => {
    const link = event.target?.closest?.("a[data-turbo-confirm]")
    if (link) last = link
  }, true)

  return {
    sourceFor(form, message) {
      const generated = form?.hasAttribute("hidden") && form.getAttribute("data-turbo") === "true"
      const link = last
      last = null
      return generated && link?.getAttribute("data-turbo-confirm") === message ? link : null
    }
  }
}

function meta(root, name) {
  return root?.querySelector?.(`meta[name="${name}"]`)?.getAttribute("content") || null
}

function isTrue(value) {
  return value === "" || value === "true"
}

// For tests: forget a previous installConfirm.
export function resetConfirm() {
  installed = false
}
