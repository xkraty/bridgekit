// Pure helpers for pager (see docs/components/pager.md). No imports, so
// test/javascript runs them under plain Node.

// Where a sideways drag belongs to something other than the pager: controls
// that are dragged themselves, bridgekit's own swipe rows, and whatever the
// app marks.
export const IGNORE = '[data-bridgekit-pager-ignore], .bridgekit-swipe, input[type="range"], [contenteditable]:not([contenteditable="false"])'

// Whether an element scrolls sideways by itself.
export function scrollsSideways(element, styleOf = globalThis.getComputedStyle) {
  return element.scrollWidth > element.clientWidth && /^(auto|scroll)$/.test(styleOf(element).overflowX)
}

// Whether a drag from `target` may turn the pager's `page`: it starts in it,
// or on the bare page below it (short content on a tall screen), and nothing
// from there up to the pager wants sideways drags for itself.
export function mayTurn(target, page, y, styleOf = globalThis.getComputedStyle) {
  if (!page.contains(target)) return target.contains(page) && y >= page.getBoundingClientRect().top
  if (target.closest(IGNORE)) return false
  for (let element = target; element !== page; element = element.parentElement) {
    if (scrollsSideways(element, styleOf)) return false
  }
  return true
}

// "touch"'s data: whether the drag may turn the page, and where the pager's
// content starts, in CSS px from the top of the document.
export function touchPayload({ target, touches }, page, view = globalThis) {
  const selecting = view.getSelection?.()?.isCollapsed === false
  return {
    turns: touches.length === 1 && !selecting && mayTurn(target, page, touches[0].clientY, view.getComputedStyle),
    top: page.getBoundingClientRect().top + (view.scrollY || 0)
  }
}

// A click that asks for a new tab or a download is the browser's.
export function isPlainClick({ button = 0, metaKey, ctrlKey, shiftKey, altKey }) {
  return button === 0 && !metaKey && !ctrlKey && !shiftKey && !altKey
}
