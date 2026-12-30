// node --test test/javascript/ — the autocomplete controllers' helpers.
import { test } from "node:test"
import assert from "node:assert/strict"
import { filterOptions, normalizeOption, optionsURL, OptionSearch } from "../../app/javascript/bridgekit/helpers/autocomplete.js"

const base = "https://app.test/contacts/1/edit"
const rita = { value: "1", title: "Rita Pérez", subtitle: "Milano" }
const elena = { value: "2", title: "Elena Fabbri" }

// A server that answers when told to.
function server() {
  const calls = []
  const fetch = (url, { signal }) => new Promise((resolve, reject) => {
    signal.addEventListener("abort", () => reject(new Error("aborted")))
    calls.push({ url, signal, answer: (body, ok = true) => resolve({ ok, json: async () => body }), fail: () => reject(new Error("offline")) })
  })
  return { calls, fetch }
}

function search(config, options = {}) {
  const results = []
  return { results, search: new OptionSearch(config, result => results.push(result), { base, ...options }) }
}

test("an option is strings, with an absolute image and an icon for each platform", () => {
  assert.deepEqual(normalizeOption({ value: 7, title: " Rita ", subtitle: null, image: "/a.png", icon: "person", android_icon: "ic_person" }, base),
                   { value: "7", title: "Rita", image: "https://app.test/a.png", iosIcon: "person", androidIcon: "ic_person" })
  assert.equal(normalizeOption({ title: "No value" }, base), null)
  assert.equal(normalizeOption(null, base), null)
  assert.equal(normalizeOption({ ...rita, image: "http://[" }, base).image, undefined)
})

test("finds every word, whatever the accents and order", () => {
  assert.deepEqual(filterOptions([ rita, elena ], "perez RIT"), [ rita ])
  assert.deepEqual(filterOptions([ rita, elena ], "rita milano"), [ rita ])
  assert.deepEqual(filterOptions([ rita, elena ], " "), [ rita, elena ])
  assert.deepEqual(filterOptions([ rita, elena ], "zzz"), [])
})

test("asks the url with q, keeping its params", () => {
  assert.equal(optionsURL("/people.json?except=3", "ri ta", base), "https://app.test/people.json?except=3&q=ri+ta")
})

test("options in the page are searched there; none comes first, only with nothing typed", async () => {
  const { search: source, results } = search({ options: [ rita, elena ], none: "Nobody", empty: "No one called “%{query}”." })
  await source.run("")
  await source.run("ele")
  await source.run("$& ")

  assert.deepEqual(results, [
    { query: "", options: [ { value: "", title: "Nobody" }, rita, elena ] },
    { query: "ele", options: [ elena ] },
    { query: "$& ", options: [], note: "No one called “$&”." }
  ])
})

test("shows the server's options and note, from an object or an array", async () => {
  const { calls, fetch } = server()
  const { search: source, results } = search({ url: "/people.json", empty: "No results" }, { fetch })

  const first = source.run("")
  calls[0].answer({ options: [ rita ], note: "Type a name to find the rest." })
  await first
  const second = source.run("e")
  calls[1].answer([ elena ])
  await second

  assert.deepEqual(results, [ { query: "", options: [ rita ], note: "Type a name to find the rest." }, { query: "e", options: [ elena ] } ])
  assert.deepEqual(source.find("2"), elena)
  assert.equal(source.find("3"), null)
})

test("drops what an older query finds", async () => {
  const { calls, fetch } = server()
  const { search: source, results } = search({ url: "/people.json" }, { fetch })

  const older = source.run("r")
  const newer = source.run("ri")
  assert.equal(calls[0].signal.aborted, true)
  calls[1].answer([ rita ])
  await Promise.all([ older, newer ])

  assert.deepEqual(results.map(({ query }) => query), [ "ri" ])
})

test("says so when the list can't be loaded, and still lets the choice be cleared", async () => {
  const { calls, fetch } = server()
  const { search: source, results } = search({ url: "/people.json", none: "Nobody", error: "Couldn’t load" }, { fetch })

  const offline = source.run("")
  calls[0].fail()
  await offline
  const refused = source.run("r")
  calls[1].answer({}, false)
  await refused

  assert.deepEqual(results, [
    { query: "", options: [ { value: "", title: "Nobody" } ], note: "Couldn’t load" },
    { query: "r", options: [], note: "Couldn’t load" }
  ])
})

test("waits for a pause in the typing before asking the server", () => {
  const { calls, fetch } = server()
  const pending = new Map()
  const timers = { setTimeout: (run, delay) => { pending.set(delay, run); return delay }, clearTimeout: id => pending.delete(id) }
  const { search: source } = search({ url: "/people.json", delay: 250 }, { fetch, timers })

  source.type("r")
  source.type("ri")
  assert.equal(calls.length, 0)
  pending.get(250)()
  assert.deepEqual(calls.map(({ url }) => url), [ "https://app.test/people.json?q=ri" ])
})
