// Pure helpers shared by the controllers built on items (title-menu,
// segments, menu, nav-button, fab, tab-action). No imports, so test/javascript runs them
// under plain Node.

// The attributes an item's native rendering depends on. A change to any of
// them (a Turbo morph flipping data-bridge-selected, say) resends the control.
export const ITEM_ATTRIBUTES = [
  "data-bridge-title",
  "data-bridge-ios-icon",
  "data-bridge-android-icon",
  "data-bridge-selected",
  "data-bridge-destructive",
  "data-bridge-color"
]

// What the native side gets for one item element (see docs/components/).
export function itemPayload(element, { destructive = true } = {}) {
  const data = element.dataset
  const item = {
    title: data.bridgeTitle ?? element.textContent.trim(),
    selected: data.bridgeSelected === "true"
  }
  if (data.bridgeIosIcon) item.iosIcon = data.bridgeIosIcon
  if (data.bridgeAndroidIcon) item.androidIcon = data.bridgeAndroidIcon
  if (destructive && data.bridgeDestructive === "true") item.destructive = true
  // A hex colour or an app colour's name; nav-button, toolbar and fab use it.
  if (data.bridgeColor?.trim()) item.color = data.bridgeColor.trim()
  return item
}

// Calls `callback` once after any burst of changes to the items: added,
// removed, or one of `attributes` (ITEM_ATTRIBUTES by default) changed.
// Returns the observer, for disconnect().
export function watchItems(element, callback, { schedule = queueMicrotask, attributes = ITEM_ATTRIBUTES } = {}) {
  let queued = false
  const observer = new MutationObserver(() => {
    if (queued) return
    queued = true
    schedule(() => {
      queued = false
      callback()
    })
  })
  observer.observe(element, { subtree: true, childList: true, attributes: true, attributeFilter: attributes })
  return observer
}
