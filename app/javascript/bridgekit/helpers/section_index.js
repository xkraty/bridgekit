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
