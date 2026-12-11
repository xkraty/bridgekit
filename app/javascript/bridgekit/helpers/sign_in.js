// Pure helpers for the sign-in controller (docs/components/sign-in.md). No
// imports, so test/javascript runs them under plain Node.

export const PROVIDERS = [ "apple", "google" ]
const STATUSES = [ "signed-in", "cancelled", "failed", "unavailable" ]

// The fields the form posts, in the names the server reads, and the reply
// keys they come from.
const FIELDS = { provider: "provider", idToken: "id_token", authorizationCode: "authorization_code",
                 nonce: "nonce", email: "email", givenName: "given_name", familyName: "family_name" }

// Whether this app can sign in with `provider`: Sign in with Apple is native
// on iOS only, so Android's app hides its button.
export function providerAvailable(provider, userAgent = "") {
  if (!PROVIDERS.includes(provider)) return false
  return provider !== "apple" || !/Android/i.test(userAgent)
}

// The native reply, checked: an unknown status is "failed", and only a
// sign-in with an id token counts as one.
export function signInReply(data) {
  const status = STATUSES.includes(data?.status) ? data.status : "failed"
  if (status !== "signed-in") return { status, ...(typeof data?.error === "string" ? { error: data.error } : {}) }
  if (typeof data.idToken !== "string" || data.idToken === "") return { status: "failed", error: "no id token" }

  const reply = { status }
  for (const key of Object.keys(FIELDS)) {
    if (typeof data[key] === "string" && data[key] !== "") reply[key] = data[key]
  }
  return reply
}

// The [name, value] pairs the form posts for a sign-in: provider, id_token,
// authorization_code, nonce, email, given_name, family_name, those the
// reply has. `scope` nests them as scope[id_token].
export function signInFields(reply, scope = "") {
  return Object.entries(FIELDS)
    .filter(([ key ]) => typeof reply[key] === "string")
    .map(([ key, name ]) => [ scope ? `${scope}[${name}]` : name, reply[key] ])
}
