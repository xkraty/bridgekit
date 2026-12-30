// What bridgekit--day-pager works out apart from the page, for its tests.

// The day a tap or a picked date asks for: the link's own, else the field's.
export function dayPagerDate(event) {
  const date = event.params?.date ?? event.target?.value
  return /^\d{4}-\d{2}-\d{2}$/.test(date ?? "") ? date : null
}

// One day's address with its origin, {date} left as it is.
export function dayPagerUrl(url, origin) {
  return url.startsWith("/") ? origin + url : url
}
