// Pure helpers for the swipe and segments-swipe controllers
// (docs/components/swipe.md, docs/components/segments.md). No imports, so test/javascript runs them under plain Node.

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

// Which way a released page turns: 1 (the next one, dragged to the left), -1
// (the one before) or 0. A flick goes the way it moves, unless that is back
// where the drag came from; a slow release turns past a third of the width.
export function turn(offset, velocity, width) {
  if (Math.abs(velocity) >= FLICK) return Math.sign(velocity) === Math.sign(offset) ? -Math.sign(offset) : 0
  return Math.abs(offset) > width / 3 ? -Math.sign(offset) : 0
}

// How far something dragged past its end moves: iOS's rubber band.
export function rubberBand(offset, width) {
  return Math.sign(offset) * (1 - 1 / (Math.abs(offset) * 0.55 / width + 1)) * width
}
