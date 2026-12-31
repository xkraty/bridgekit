// Pure helpers for pager (see docs/components/pager.md). No imports, so
// test/javascript runs them under plain Node.

// Where a sideways drag belongs to something other than the pager: controls
// that are dragged themselves, bridgekit's own swipe rows, and whatever the
// app marks.
export const IGNORE = '[data-bridgekit-pager-ignore], [data-swipe="off"], .bridgekit-swipe, input[type="range"], [contenteditable]:not([contenteditable="false"])'

// Whether an element scrolls sideways by itself.
export function scrollsSideways(element, styleOf = globalThis.getComputedStyle) {
  return element.scrollWidth > element.clientWidth && /^(auto|scroll)$/.test(styleOf(element).overflowX)
}

// Whether a drag from `target` may turn the pager's `page`: it starts in it,
// or on the bare page below it (short content on a tall screen), and nothing
// from there up to the pager wants sideways drags for itself.
export function mayTurn(target, page, y, styleOf = globalThis.getComputedStyle) {
  if (!page.contains(target)) return target.contains(page) && y >= page.getBoundingClientRect().top
  if (page.contains(target.closest(IGNORE))) return false
  for (let element = target; element !== page; element = element.parentElement) {
    if (scrollsSideways(element, styleOf)) return false
  }
  return true
}

// Whether a finger there may pull the page past its end: it scrolls the page,
// not something inside it, and the app hasn't kept the spot for itself.
export function mayPull(target, styleOf = globalThis.getComputedStyle) {
  if (target.closest('[data-bridgekit-pager-ignore], [contenteditable]:not([contenteditable="false"])')) return false
  for (let element = target; element?.parentElement?.parentElement; element = element.parentElement) {
    if (element.scrollHeight > element.clientHeight && /^(auto|scroll)$/.test(styleOf(element).overflowY)) return false
  }
  return true
}

// How far down the screen the pager starts showing, in CSS px: its own top,
// or the bottom of what stays over it (a sticky header).
export function visibleTop(page, root = globalThis.document) {
  const { top, left, width } = page.getBoundingClientRect()
  let y = Math.max(0, top)
  for (let covers = 0; covers < 5; covers++) {
    let over = root.elementFromPoint(left + width / 2, y + 1)
    if (!over || page.contains(over) || over.contains(page)) break
    while (over.parentElement && !over.parentElement.contains(page)) over = over.parentElement
    const { bottom } = over.getBoundingClientRect()
    if (bottom <= y) break
    y = bottom
  }
  return y
}

const rowsOf = page => [ ...page.querySelectorAll("[data-bridgekit-pager-at]") ]
const valueOf = row => Number(row.dataset.bridgekitPagerAt)

// The row at the top of what shows (an hour of the day): its value, how far
// down the screen the page shows from, and how much of the row is above that.
// null in a page that marks none.
export function rowShown(page, visible) {
  const row = rowsOf(page).find(row => row.getBoundingClientRect().bottom > visible + 8)
  return row ? { value: valueOf(row), y: visible, past: visible - row.getBoundingClientRect().top } : null
}

// How far to scroll a page so its row of that value, or the last one before
// it, is where the other page's was; a shorter row still shows its end. null
// when it marks none.
export function scrollToRow(page, { value, y, past = 0 }, scrollY = globalThis.scrollY) {
  const rows = rowsOf(page)
  const row = rows.filter(row => valueOf(row) <= value).at(-1) ?? rows[0]
  if (!row) return null

  const { top, bottom } = row.getBoundingClientRect()
  return Math.max(0, top + scrollY - y + Math.min(past, Math.max(0, bottom - top - 9)))
}

// "touch"'s data: whether a drag sideways may turn the page and one up or down
// may pull it past its end, where the pager's
// content starts from the top of the document, where it starts showing on
// screen, and the row there.
export function touchPayload({ target, touches }, page, view = globalThis) {
  const selecting = view.getSelection?.()?.isCollapsed === false
  const visible = visibleTop(page, view.document)
  const drags = touches.length === 1 && !selecting
  return {
    turns: drags && mayTurn(target, page, touches[0].clientY, view.getComputedStyle),
    pulls: drags && mayPull(target, view.getComputedStyle),
    top: page.getBoundingClientRect().top + (view.scrollY || 0),
    visible,
    at: rowShown(page, visible)
  }
}

// The colour behind the page's content as #rrggbb, for what a pull uncovers;
// null when it sets none. Drawn, as CSS has many ways to write a colour.
export function pageColor(root = globalThis.document) {
  const color = [ root.documentElement, root.body ].map(element => getComputedStyle(element).backgroundColor)
    .find(color => !/^(transparent|rgba\(.*, 0\))$/.test(color))
  if (!color) return null

  const brush = Object.assign(root.createElement("canvas"), { width: 1, height: 1 }).getContext("2d")
  brush.fillStyle = color
  brush.fillRect(0, 0, 1, 1)
  return `#${[ ...brush.getImageData(0, 0, 1, 1).data ].slice(0, 3).map(part => part.toString(16).padStart(2, "0")).join("")}`
}

// The pager's frame as the server sent it, before anything on the page has
// touched it, for the app to hand to the page that turns to it, with the time
// on it. null without one.
export function pagerSource(root, now = Date.now()) {
  const html = root?.querySelector?.(".bridgekit-pager")?.closest("turbo-frame")?.outerHTML
  return html?.replace("<turbo-frame", `<turbo-frame data-bridgekit-pager-loaded="${now}"`) ?? null
}

// When the server sent that frame; now, for one that comes from it this moment.
export function loadedAt(html, now = Date.now()) {
  return Number(html?.match(/^<turbo-frame data-bridgekit-pager-loaded="(\d+)"/)?.[1] ?? now)
}

// Whether a page loaded then may have changed since.
export function isOld(loadedAt, now = Date.now()) {
  return now - loadedAt > 30_000
}

// Whether new content would take away what somebody is doing in the page: a
// field with the cursor in it or changed, an open dialog.
export function isInUse(page, root = globalThis.document) {
  const fields = [ ...page.querySelectorAll("input, textarea, select") ]
  return page.querySelector("dialog[open]") !== null || fields.some(field => field === root.activeElement || isChanged(field))
}

function isChanged(field) {
  if (field.type === "hidden") return false
  if (field.type === "checkbox" || field.type === "radio") return field.checked !== field.defaultChecked
  // These have a value of the browser's when the page gives none.
  if ((field.type === "range" || field.type === "color") && !field.defaultValue) return false
  if (!field.options) return field.value !== field.defaultValue

  const options = [ ...field.options ]
  return options.some(option => option.defaultSelected) && options.some(option => option.selected !== option.defaultSelected)
}

// A click that asks for a new tab or a download is the browser's.
export function isPlainClick({ button = 0, metaKey, ctrlKey, shiftKey, altKey }) {
  return button === 0 && !metaKey && !ctrlKey && !shiftKey && !altKey
}

// The page the app was asked for on another screen, before it came back to
// the pager's (PagerRouteDecisionHandler): it leaves the URL, with the time,
// for the pager to show at once. One left long ago was for a screen that
// never came.
export function askedElsewhere(storage, now = Date.now()) {
  const asked = storage.getItem("bridgekit-pager:asked")
  if (!asked) return null

  storage.removeItem("bridgekit-pager:asked")
  const [ , at, url ] = asked.match(/^(\d+) (.+)$/) ?? []
  return url && now - at < 60_000 ? url : null
}
