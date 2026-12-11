// Pure helpers for the payloads of "push" and "permissions"
// (docs/components/push.md, docs/components/permissions.md). No imports, so
// test/javascript runs them under plain Node.

export const AUTHORIZATIONS = ["granted", "denied", "undetermined"]
export const PLATFORMS = ["apple", "google"]

// The native reply, read defensively: an authorization it doesn't know is
// "undetermined", and there is a token only when permission was granted.
export function pushReply(data = {}) {
  const authorization = AUTHORIZATIONS.includes(data?.authorization) ? data.authorization : "undetermined"
  const reply = {
    authorization,
    platform: PLATFORMS.includes(data?.platform) ? data.platform : "",
    device: typeof data?.device === "string" ? data.device : ""
  }
  const token = typeof data?.token === "string" ? data.token.trim() : ""
  if (authorization === "granted" && token) reply.token = token
  return reply
}

// Where a reply goes and what is POSTed: the token to `url`, or with no
// token the authorization to `authorizationUrl` (token ""). Null when there
// is nowhere to send it.
export function pushRequest(reply, { url, authorizationUrl, param = "notification_token" } = {}) {
  const target = reply.token ? url : authorizationUrl
  if (!target) return null
  const { token = "", platform, device, authorization } = reply
  return { url: target, body: { [param || "notification_token"]: { token, platform, device, authorization } } }
}

export const PERMISSIONS = ["notifications", "contacts", "camera", "location"]
export const PERMISSION_STATUSES = ["granted", "limited", "denied", "undetermined"]

// The permissions reply, read defensively: one known status per known
// permission; anything missing or unknown is "undetermined".
export function permissionsReply(data = {}) {
  return Object.fromEntries(PERMISSIONS.map(name => {
    const status = data?.[name]
    return [name, PERMISSION_STATUSES.includes(status) ? status : "undetermined"]
  }))
}
