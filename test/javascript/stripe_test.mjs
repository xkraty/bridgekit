// node --test test/javascript/ — the payloads of "stripe-payment" and "stripe-onboarding".
import { test } from "node:test"
import assert from "node:assert/strict"
import { linkReply, nextVisit, onboardingLink, onboardingReply, onboardingSession, paymentReply, paymentSheet, redirectOf, requestJSON }
  from "../../app/javascript/bridgekit/helpers/stripe.js"

test("paymentSheet keeps what the apps read", () => {
  const sheet = paymentSheet({
    publishableKey: "pk", paymentIntent: "pi_secret", merchantName: "Agendyo", style: "dark", delayedPaymentMethods: true,
    customer: { id: "cus_1", ephemeralKey: "ek_1", extra: 1 }, applePay: { merchantId: "m", countryCode: "ES" },
    googlePay: { countryCode: "ES", test: true }, appearance: { primary: "#000", cornerRadius: 8, font: "x" }, unknown: 1
  })

  assert.deepEqual(sheet, {
    publishableKey: "pk", paymentIntent: "pi_secret", merchantName: "Agendyo", style: "dark", delayedPaymentMethods: true,
    customer: { id: "cus_1", ephemeralKey: "ek_1" }, applePay: { merchantId: "m", countryCode: "ES" },
    googlePay: { countryCode: "ES", test: true }, appearance: { primary: "#000", cornerRadius: 8 }
  })
})

test("paymentSheet needs a key and exactly one intent", () => {
  assert.deepEqual(paymentSheet({ paymentIntent: "pi" }), { error: "no publishable key" })
  assert.ok(paymentSheet({ publishableKey: "pk" }).error)
  assert.ok(paymentSheet({ publishableKey: "pk", paymentIntent: "a", setupIntent: "b" }).error)
  assert.deepEqual(paymentSheet({ publishableKey: "pk", setupIntent: "seti" }), { publishableKey: "pk", setupIntent: "seti" })
})

test("paymentSheet drops a customer without a key or session, and half an Apple Pay", () => {
  const sheet = paymentSheet({ publishableKey: "pk", paymentIntent: "pi", customer: { id: "cus" }, applePay: { merchantId: "m" } })
  assert.deepEqual(sheet, { publishableKey: "pk", paymentIntent: "pi" })
})

test("onboardingSession keeps the options and needs a client secret", () => {
  assert.deepEqual(onboardingSession({
    publishableKey: "pk", clientSecret: "accs", title: "Payouts", collect: "eventually_due", futureRequirements: "maybe",
    requirements: { only: [ "external_account", 3 ] }, skipTermsOfServiceCollection: false
  }), { publishableKey: "pk", clientSecret: "accs", title: "Payouts", collect: "eventually_due",
        requirements: { only: [ "external_account" ] }, skipTermsOfServiceCollection: false })
  assert.deepEqual(onboardingSession({ publishableKey: "pk" }), { error: "no account session client secret" })
})

test("replies are read defensively", () => {
  assert.deepEqual(paymentReply({ status: "completed", extra: 1 }), { status: "completed" })
  assert.deepEqual(paymentReply({ status: "paid" }), { status: "failed" })
  assert.deepEqual(paymentReply(undefined), { status: "failed" })
  assert.deepEqual(onboardingReply({ status: "needs-secret" }), { status: "needs-secret" })
  assert.deepEqual(onboardingReply({ status: "failed", error: "offline" }), { status: "failed", error: "offline" })
})

test("nextVisit goes on only after the outcome that finishes", () => {
  assert.equal(nextVisit({ status: "completed" }, "/orders/1", "/pay", "completed"), "/orders/1")
  assert.equal(nextVisit({ status: "completed" }, "", "/pay", "completed"), "/pay")
  assert.equal(nextVisit({ status: "canceled" }, "/orders/1", "/pay", "completed"), null)
  assert.equal(redirectOf({ redirect: "/done" }), "/done")
  assert.equal(redirectOf({ clientSecret: "x" }), null)
})

test("requestJSON posts with the token and reads JSON or the server's error", async () => {
  const calls = []
  const fake = (status, body, type = "application/json") => async (url, init) => {
    calls.push([ url, init ])
    return { ok: status < 300, status, headers: { get: () => type }, json: async () => body }
  }

  assert.deepEqual(await requestJSON("/pay", "body", { token: "t", fetch: fake(200, { a: 1 }) }), { a: 1 })
  assert.equal(calls[0][1].method, "POST")
  assert.equal(calls[0][1].headers["X-CSRF-Token"], "t")
  assert.equal(calls[0][1].headers.Accept, "application/json")

  await assert.rejects(requestJSON("/pay", null, { fetch: fake(422, { error: "Sold out" }) }), /Sold out/)
  await assert.rejects(requestJSON("/pay", null, { fetch: fake(200, null, "text/html") }), /HTTP 200/)
})

test("onboardingLink needs a web page and the app's scheme", () => {
  assert.deepEqual(onboardingLink({ link: "https://connect.stripe.com/setup/e/x", callbackScheme: "myapp", extra: 1 }),
    { url: "https://connect.stripe.com/setup/e/x", callbackScheme: "myapp" })
  assert.equal(onboardingLink({ link: "javascript:alert(1)", callbackScheme: "myapp" }).error, "no link")
  assert.equal(onboardingLink({ link: "https://x.test" }).error, "no callback scheme")
  assert.equal(onboardingLink(null).error, "no link")
})

test("linkReply reads the link mode's statuses", () => {
  assert.deepEqual(linkReply({ status: "returned", error: null }), { status: "returned" })
  assert.deepEqual(linkReply({ status: "closed" }), { status: "closed" })
  assert.deepEqual(linkReply({ status: "exited" }), { status: "failed" })
})
