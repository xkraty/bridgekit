// Pure helpers for the swipe controller (docs/components/swipe.md). No
// imports, so test/javascript runs them under plain Node.

// A release at least this fast (px/ms) is a flick.
export const FLICK = 0.35

// Where a released row settles: "leading", "trailing" or null (shut). A
// flick goes the way it moves (back towards shut from an open side); a
// slow release keeps whichever side is more than half open.
export function settle(offset, velocity, leading, trailing) {
  if (Math.abs(velocity) >= FLICK) {
    if (velocity < 0) return offset > 0 || !trailing ? null : "trailing"
    return offset < 0 || !leading ? null : "leading"
  }
  if (leading && offset > leading / 2) return "leading"
  if (trailing && offset < -trailing / 2) return "trailing"
  return null
}
