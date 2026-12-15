// Pure helpers for "stripe-payment" and "stripe-onboarding"
// (docs/components/stripe-payment.md, docs/components/stripe-onboarding.md).
// No imports, so test/javascript runs them under plain Node.

export const PAYMENT_STATUSES = [ "completed", "canceled", "failed", "unavailable" ]
export const ONBOARDING_STATUSES = [ "exited", "needs-secret", "failed", "unavailable" ]
export const LINK_STATUSES = [ "returned", "closed", "failed", "unavailable" ]

const APPEARANCE = [ "primary", "background", "text", "secondaryText", "danger", "border", "cornerRadius" ]

// POSTs the form's fields to `url` asking for JSON, with the page's
// session and CSRF token, and reads the answer. Throws with the server's
// `error` (or the HTTP status) when it isn't a JSON 2xx.
export async function requestJSON(url, body, { token, fetch = globalThis.fetch } = {}) {
  const headers = { Accept: "application/json" }
  if (token) headers["X-CSRF-Token"] = token
  const response = await fetch(url, { method: "POST", body, headers, credentials: "same-origin" })
  const type = response.headers?.get?.("Content-Type") || ""
  const data = type.includes("json") ? await response.json() : null
  if (!response.ok || !data) throw new Error(typeof data?.error === "string" ? data.error : `HTTP ${response.status}`)
  return data
}

// The server's answer may send the page elsewhere instead ({ redirect }),
// when there is nothing to pay or the account is already set up.
export function redirectOf(data) {
  return typeof data?.redirect === "string" && data.redirect ? data.redirect : null
}

// "pay"'s payload: the server's answer, checked. { error } when it can't
// open a sheet.
export function paymentSheet(data) {
  const key = string(data?.publishableKey)
  if (!key) return { error: "no publishable key" }
  const paymentIntent = string(data.paymentIntent)
  const setupIntent = string(data.setupIntent)
  if (!paymentIntent === !setupIntent) return { error: "give one of paymentIntent or setupIntent" }

  const sheet = { publishableKey: key, ...(paymentIntent ? { paymentIntent } : { setupIntent }) }
  copyStrings(data, sheet, [ "stripeAccount", "merchantName", "returnUrl", "buttonLabel" ])
  if ([ "automatic", "light", "dark" ].includes(data.style)) sheet.style = data.style
  if (typeof data.delayedPaymentMethods === "boolean") sheet.delayedPaymentMethods = data.delayedPaymentMethods

  const customer = data.customer
  if (string(customer?.id) && (string(customer.ephemeralKey) || string(customer.session))) {
    sheet.customer = { id: customer.id }
    copyStrings(customer, sheet.customer, [ "ephemeralKey", "session" ])
  }
  if (object(data.billing)) sheet.billing = data.billing
  if (string(data.applePay?.merchantId) && string(data.applePay?.countryCode)) sheet.applePay = data.applePay
  if (string(data.googlePay?.countryCode)) sheet.googlePay = data.googlePay
  const appearance = appearanceOf(data.appearance)
  if (appearance) sheet.appearance = appearance
  return sheet
}

// "present"'s payload for onboarding, checked the same way.
export function onboardingSession(data) {
  const key = string(data?.publishableKey)
  const clientSecret = string(data?.clientSecret)
  if (!key) return { error: "no publishable key" }
  if (!clientSecret) return { error: "no account session client secret" }

  const session = { publishableKey: key, clientSecret }
  copyStrings(data, session, [ "title", "fullTermsOfServiceUrl", "recipientTermsOfServiceUrl", "privacyPolicyUrl" ])
  if (typeof data.skipTermsOfServiceCollection === "boolean") session.skipTermsOfServiceCollection = data.skipTermsOfServiceCollection
  if ([ "currently_due", "eventually_due" ].includes(data.collect)) session.collect = data.collect
  if ([ "omit", "include" ].includes(data.futureRequirements)) session.futureRequirements = data.futureRequirements
  const requirements = requirementsOf(data.requirements)
  if (requirements) session.requirements = requirements
  const appearance = appearanceOf(data.appearance)
  if (appearance) session.appearance = appearance
  return session
}

// "open"'s payload for link mode: the Stripe-hosted page (an Account Link)
// and the app's scheme its return page redirects to.
export function onboardingLink(data) {
  const url = string(data?.link)
  if (!url || !/^https?:\/\//i.test(url)) return { error: "no link" }
  const callbackScheme = string(data.callbackScheme)
  if (!callbackScheme) return { error: "no callback scheme" }
  return { url, callbackScheme }
}

// The native replies, read defensively: an unknown status is "failed".
export function paymentReply(data) {
  return reply(data, PAYMENT_STATUSES)
}

export function onboardingReply(data) {
  return reply(data, ONBOARDING_STATUSES)
}

export function linkReply(data) {
  return reply(data, LINK_STATUSES)
}

// Where the page goes after a payment or an onboarding: the url given,
// else the page itself again. Null when it should stay.
export function nextVisit(reply, url, here, done) {
  if (reply.status !== done) return null
  return url || here
}

function reply(data, statuses) {
  const status = statuses.includes(data?.status) ? data.status : "failed"
  return { status, ...(string(data?.error) ? { error: data.error } : {}) }
}

function appearanceOf(value) {
  if (!object(value)) return null
  const appearance = {}
  for (const key of APPEARANCE) {
    if (key === "cornerRadius") {
      if (typeof value[key] === "number" && value[key] >= 0) appearance[key] = value[key]
    } else if (string(value[key])) {
      appearance[key] = value[key]
    }
  }
  return Object.keys(appearance).length ? appearance : null
}

function requirementsOf(value) {
  for (const key of [ "only", "exclude" ]) {
    const list = Array.isArray(value?.[key]) ? value[key].filter(string) : []
    if (list.length) return { [key]: list }
  }
  return null
}

function copyStrings(from, to, keys) {
  for (const key of keys) if (string(from[key])) to[key] = from[key]
}

function string(value) {
  return typeof value === "string" && value !== "" ? value : null
}

function object(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}
