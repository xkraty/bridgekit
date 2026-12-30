// The web half of the "day-pager" bridge component: days to swipe between,
// as native pages under a header of the page's own. Native halves:
// ios/Sources/Bridgekit/DayPagerComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/DayPagerComponent.kt.
// Bridgekit::DayPager writes its data; contract in docs/components/day-pager.md.
//
// Web → native:
//   "connect"    { date, url, top }  url has {date} where the day goes; top is
//                where the days start, in CSS pixels from the top of the page
//   "layout"     { top }             the header's height changed
//   "show"       { date }            a day tapped in the header, or picked
//   "disconnect"
// Native → web, the reply to "connect", for every day that settles:
//   { date }
//
// The day on screen is the shell's from then on: a page that connects again
// (saved, restored, another segment) is told it. Each one told is a
// bridgekit--day-pager:day event with { date }, for the header to follow.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { dayPagerDate, dayPagerUrl } from "bridgekit/helpers/day_pager"

export default class extends BridgeComponent {
  static component = "day-pager"
  static targets = ["page"]
  static values = { date: String, url: String }

  #top = null
  #observer = null
  #connected = false

  connect() {
    super.connect()
    this.#connected = true
    this.#connectNative()
    this.#observer = new ResizeObserver(() => this.#layout())
    for (const element of this.#above()) this.#observer.observe(element)
  }

  disconnect() {
    this.#connected = false
    this.#observer?.disconnect()
    super.disconnect()
    this.send("disconnect")
  }

  // The same days in another version (a filter, another person).
  urlValueChanged() {
    if (this.#connected) this.#connectNative()
  }

  show(event) {
    const date = dayPagerDate(event)
    if (!date) return

    event.preventDefault()
    this.send("show", { date })
  }

  #connectNative() {
    this.#top = this.#measure()
    const url = dayPagerUrl(this.urlValue, location.origin)
    this.send("connect", { date: this.dateValue, url, top: this.#top }, ({ data }) => this.#settled(data?.date))
  }

  #settled(date) {
    if (!date) return

    this.dateValue = date
    this.dispatch("day", { detail: { date } })
  }

  #layout() {
    const top = this.#measure()
    if (top === this.#top) return

    this.#top = top
    this.send("layout", { top })
  }

  // Everything before the days on the page: the header, and what is over it,
  // such as a title that hides once the shell shows its own.
  * #above() {
    for (let element = this.pageTarget; element && element !== document.body; element = element.parentElement) {
      for (let before = element.previousElementSibling; before; before = before.previousElementSibling) yield before
    }
  }

  #measure() {
    return Math.ceil(this.pageTarget.getBoundingClientRect().top + window.scrollY)
  }
}
