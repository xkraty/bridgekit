// Pure helpers for the components that act once when their element appears
// (toast, haptic on connect, review). No imports, so test/javascript runs
// them under plain Node.

// True the first time `name` runs for `element`, false after. It marks the
// element (data-bridgekit-done="toast haptic"), and Turbo snapshots the DOM
// with that mark, so the page restored from cache doesn't run it again. Never
// true on Turbo's cache preview, which is shown before the real page renders.
export function once(element, name, root = globalThis.document) {
  if (root?.documentElement?.hasAttribute("data-turbo-preview")) return false
  const done = (element.getAttribute("data-bridgekit-done") || "").split(" ").filter(Boolean)
  if (done.includes(name)) return false
  element.setAttribute("data-bridgekit-done", [ ...done, name ].join(" "))
  return true
}
