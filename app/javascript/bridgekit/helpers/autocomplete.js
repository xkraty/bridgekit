// What the autocomplete's two halves share (docs/components/autocomplete.md):
// reading the options, searching them, and filling the field. No imports, so
// test/javascript runs it under plain Node.

const TEXTS = [ "subtitle", "initials", "color" ]

// An option as the page or the server wrote it, as the messages carry it:
// strings only, a URL made absolute, icon: for both platforms. Null for one
// without a value or a title.
export function normalizeOption(option, base) {
  const value = text(option?.value)
  const title = text(option?.title)
  if (!value || !title) return null

  const normalized = { value, title }
  for (const key of TEXTS) {
    if (text(option[key])) normalized[key] = text(option[key])
  }
  const iosIcon = text(option.ios_icon) || text(option.icon)
  const androidIcon = text(option.android_icon) || text(option.icon)
  if (iosIcon) normalized.iosIcon = iosIcon
  if (androidIcon) normalized.androidIcon = androidIcon
  try {
    if (text(option.image)) normalized.image = new URL(text(option.image), base).href
  } catch { /* no image, then */ }
  return normalized
}

function text(value) {
  return typeof value === "string" || typeof value === "number" ? String(value).trim() : ""
}

// The options with every word of the query in their title or subtitle,
// whatever its case and accents.
export function filterOptions(options, query) {
  const words = fold(query).split(/\s+/).filter(Boolean)
  return options.filter(({ title, subtitle = "" }) => {
    const haystack = fold(`${title} ${subtitle}`)
    return words.every(word => haystack.includes(word))
  })
}

function fold(string) {
  return String(string ?? "").normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase()
}

// Where the options for a query are: url: with q=, keeping its own params.
export function optionsURL(url, query, base) {
  const result = new URL(url, base)
  result.searchParams.set("q", query)
  return result.href
}

// Runs the searches of one open sheet and hands each result to `onResults`:
//   { query, options, note? }
// The "none" row comes first while nothing is typed. note is the server's
// ("type to find the rest"), or why there are no options. Results for a query
// that has since changed are dropped, and the request behind them aborted.
export class OptionSearch {
  #config
  #onResults
  #base
  #fetch
  #timers
  #timer = null
  #request = null
  #shown = new Map()

  constructor(config, onResults, { base = globalThis.location?.href, fetch = (...args) => globalThis.fetch(...args), timers = globalThis } = {}) {
    this.#config = config
    this.#onResults = onResults
    this.#base = base
    this.#fetch = fetch
    this.#timers = timers
  }

  // A beat after the last keystroke; at once where nothing is asked of a server.
  type(query) {
    this.stop()
    if (this.#config.url) {
      this.#timer = this.#timers.setTimeout(() => this.run(query), this.#config.delay ?? 250)
    } else {
      this.run(query)
    }
  }

  async run(query) {
    this.stop()
    const request = this.#request = new AbortController()
    const asked = query.trim()
    let found
    try {
      found = this.#config.url ? await this.#load(asked, request.signal) : { options: this.#read(this.#config.options, asked) }
    } catch {
      found = { options: [], note: this.#config.error }
    }
    if (request.signal.aborted) return

    const { none, empty = "" } = this.#config
    const options = none && !asked ? [ { value: "", title: none }, ...found.options ] : found.options
    const note = found.note || (found.options.length ? "" : empty.replace("%{query}", () => asked))
    for (const option of options) this.#shown.set(option.value, option)
    // With only "none" to show and nothing typed, "no results" would answer nothing.
    this.#onResults({ query, options, ...(note && (found.note || asked || !none) ? { note } : {}) })
  }

  stop() {
    this.#timers.clearTimeout(this.#timer)
    this.#request?.abort()
    this.#request = null
  }

  // The option shown under a value, so only one the page offered is written.
  find(value) {
    return this.#shown.get(value) || null
  }

  #read(options, query) {
    return filterOptions(this.#normalize(options), query)
  }

  async #load(query, signal) {
    const response = await this.#fetch(optionsURL(this.#config.url, query, this.#base), { headers: { Accept: "application/json" }, signal })
    if (!response.ok) throw new Error(`autocomplete: ${response.status}`)
    const body = await response.json()
    const options = Array.isArray(body) ? body : body.options
    if (!Array.isArray(options)) throw new Error("autocomplete: no options in the response")
    return { options: this.#normalize(options), note: text(body.note) }
  }

  #normalize(options) {
    return options.map(option => normalizeOption(option, this.#base)).filter(Boolean)
  }
}

// The parts of the field around either controller's element.
export class AutocompleteField {
  constructor(element) {
    this.element = element
  }

  get config() { return JSON.parse(this.element.dataset.bridgekitAutocomplete || "{}") }
  get value() { return this.#part("input")?.value ?? "" }
  get disabled() { return Boolean(this.#part("button")?.disabled) }

  // Writes the choice into the form and the button. The form's own
  // controllers notice by the input and change events, as for a typed field.
  choose(option) {
    const input = this.#part("input")
    if (!input) return
    const shown = this.#part("text")
    if (shown) shown.textContent = option.value ? option.title : this.config.blank ?? ""
    input.value = option.value
    for (const type of [ "input", "change" ]) input.dispatchEvent(new Event(type, { bubbles: true }))
  }

  #part(name) {
    return this.element.querySelector(`[data-bridgekit--autocomplete-target~="${name}"]`)
  }
}
