// What nav-button and toolbar share about a click: button: the element it
// clicks, and watching that element's disabled state, so the native button
// greys out with it (a form's submit, which Turbo disables while the form
// submits). No imports.

export const STATE = ["disabled", "aria-disabled"]

const SELECTOR = "data-bridgekit--click-selector-value"

// The element a click: button clicks, or null for a link.
export function clickTarget(element, root = globalThis.document) {
  const selector = element.getAttribute(SELECTOR)
  return selector ? root.querySelector(selector) : null
}

// Calls `callback` when the disabled state of an element any of `elements`
// clicks changes. Watched through the document, by selector, so a target a
// Turbo Stream replaced is still watched. Returns the observer, or null when
// none of them clicks anything.
export function watchClickTargets(elements, callback) {
  const selectors = elements.map(element => element.getAttribute(SELECTOR)).filter(Boolean)
  if (!selectors.length) return null
  const observer = new MutationObserver(mutations => {
    if (mutations.some(({ target }) => selectors.some(selector => target.matches?.(selector)))) callback()
  })
  observer.observe(document.documentElement, { subtree: true, attributes: true, attributeFilter: STATE })
  return observer
}
