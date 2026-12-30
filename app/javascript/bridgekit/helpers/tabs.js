// Pure helper for the payload of tabs (docs/components/tabs.md). No
// imports, so test/javascript runs it under plain Node.

// What "set" sends: the menu Bridgekit::Tabs rendered with absolute URLs,
// and the page's own, for the app to know which tab it belongs to.
export function tabsPayload({ name, tabs = [] }, page) {
  return {
    name,
    url: page,
    tabs: tabs.map(({ title, href, iosIcon, androidIcon }) => ({ title, url: new URL(href, page).href, iosIcon, androidIcon }))
  }
}
