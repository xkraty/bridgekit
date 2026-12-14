// Pure helpers for section-index (docs/components/section-index.md). No
// imports, so test/javascript runs them under plain Node.

// The entry under a finger at `y`, for `count` entries spread evenly from
// `top` to `bottom`; clamped, so dragging past either end keeps the first or
// the last. null when there are no entries.
export function entryAt(y, top, bottom, count) {
  if (count <= 0) return null
  const span = bottom - top
  if (span <= 0) return 0
  return Math.min(count - 1, Math.max(0, Math.floor(((y - top) / span) * count)))
}

// The live entry nearest `index`: itself, else the closest one before it,
// else the closest one after. null when none is live.
export function nearestLive(index, live) {
  if (index === null || index === undefined) return null
  for (let i = Math.min(index, live.length - 1); i >= 0; i--) if (live[i]) return i
  for (let i = index + 1; i < live.length; i++) if (live[i]) return i
  return null
}

// The section an entry links to (its #hash's element in `root`), or null for
// a placeholder or a hash that doesn't decode.
export function sectionOf(entry, root = document) {
  if (!entry?.hash) return null
  try {
    return root.getElementById(decodeURIComponent(entry.hash.slice(1)))
  } catch {
    return null
  }
}

// What the native strip gets for one entry element.
export function entryPayload(element) {
  const entry = { title: element.textContent.trim(), live: Boolean(element.hash) }
  const label = element.getAttribute("aria-label")
  if (label) entry.label = label
  return entry
}
