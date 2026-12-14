// Pure helpers for nav-button's menu buttons (Bridgekit::NavButtons#with_menu).
// No imports, so test/javascript runs them under plain Node.

const ITEM = '[data-bridgekit--nav-button-menu-target~="item"]'

// A menu button's item elements, in order, or null for a plain button.
export function menuItems(element) {
  if (element.dataset?.bridgeMenu !== "true") return null
  return Array.from(element.querySelectorAll(ITEM))
}

// The element a reply to "connect" picks: the button at `index`, or the
// item at `item` of that button's menu.
export function navButtonChoice(buttons, { index, item } = {}) {
  const button = buttons[index]
  if (!button) return null
  if (item === undefined || item === null) return button
  return menuItems(button)?.[item] ?? null
}
