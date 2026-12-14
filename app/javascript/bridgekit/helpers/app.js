// Pure helpers for the shortcuts and app-update controllers
// (docs/components/shortcuts.md, docs/components/app-update.md). No
// imports, so test/javascript runs them under plain Node.

// Home-screen quick actions: at most 4 (iOS shows no more), each with a
// title and an absolute URL on the page's origin.
export function shortcutItems(items, base) {
  const origin = new URL(base).origin
  return (Array.isArray(items) ? items : []).flatMap(item => {
    const title = typeof item?.title === "string" ? item.title.trim() : ""
    if (!title || typeof item.href !== "string") return []
    let url
    try { url = new URL(item.href, base) } catch { return [] }
    if (url.origin !== origin) return []
    const shortcut = { title, url: url.href }
    for (const key of [ "subtitle", "icon" ]) {
      if (typeof item[key] === "string" && item[key].trim()) shortcut[key] = item[key].trim()
    }
    return [ shortcut ]
  }).slice(0, 4)
}

// Compares dotted versions numerically: "1.10" is after "1.9", "1.4" equals
// "1.4.0". Negative, zero or positive, like a sort's comparator.
export function compareVersions(a, b) {
  const parts = version => String(version || "").split(/[.+-]/).map(part => parseInt(part, 10) || 0)
  const [ left, right ] = [ parts(a), parts(b) ]
  for (let index = 0; index < Math.max(left.length, right.length); index++) {
    const difference = (left[index] || 0) - (right[index] || 0)
    if (difference) return Math.sign(difference)
  }
  return 0
}

// The minimum for this platform: one version for both, or { ios, android }.
export function minimumFor(minimum, platform) {
  if (typeof minimum === "string") return minimum
  return typeof minimum?.[platform] === "string" ? minimum[platform] : ""
}

// The native reply, checked, and whether this build is older than the minimum.
export function appUpdateStatus(data, minimum) {
  const platform = [ "ios", "android" ].includes(data?.platform) ? data.platform : ""
  const version = typeof data?.version === "string" ? data.version : ""
  const build = typeof data?.build === "string" ? data.build : ""
  const required = minimumFor(minimum, platform)
  return { platform, version, build, outdated: Boolean(version && required && compareVersions(version, required) < 0) }
}

// The alert: option, checked: its words trimmed, required a boolean; null
// without a title and an Update button (or a Later one, when not required).
export function alertPayload(alert, appStoreId) {
  let parsed = alert
  if (typeof alert === "string") {
    try { parsed = JSON.parse(alert) } catch { return null }
  }
  if (!parsed || typeof parsed !== "object") return null

  const word = key => typeof parsed[key] === "string" ? parsed[key].trim() : ""
  const payload = { title: word("title"), message: word("message"), update: word("update"), later: word("later"),
                    required: parsed.required === true }
  if (!payload.title || !payload.update || (!payload.required && !payload.later)) return null
  if (appStoreId) payload.appStoreId = appStoreId
  return payload
}
