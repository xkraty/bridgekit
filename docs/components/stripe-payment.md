# stripe-payment

A pay button that opens **Stripe's native payment sheet** (PaymentSheet):
cards with scanning, Apple Pay, Google Pay, Link, and whichever methods the
PaymentIntent allows (iDEAL, Klarna, SEPA…). The server decides everything
at tap time: the amount, the customer, the methods, the colours and the
button's text. The app ships no Stripe keys and needs no release to change
any of it.

| Half | File |
|---|---|
| Rails | `Bridgekit::StripePayment` (`app/components/bridgekit/stripe_payment.rb`) |
| Web | `bridgekit--stripe-payment` (`app/javascript/bridgekit/controllers/stripe_payment_controller.js`) |
| iOS | `StripePaymentComponent`, product **BridgekitStripe** (`ios/Sources/BridgekitStripe/StripePaymentComponent.swift`) |
| Android | `StripePaymentComponent`, module **bridgekit-stripe** (`android/bridgekit-stripe/src/main/java/dev/bridgekit/stripe/StripePaymentComponent.kt`) |

The native halves live apart from the rest of bridgekit (an SPM product
and a Gradle module of their own) so that only apps that take payments
link Stripe's SDK. See [Install](#install).

## Markup

```erb
<%= render Bridgekit::StripePayment.new(url: order_payment_path(@order), success_url: order_path(@order),
      label: "Pay #{number_to_currency(@order.total)}", class: "btn btn-primary") %>
```

It renders a `<form method="post" action="url">` with the authenticity
token and a submit button. In the app, the button:

1. POSTs the form to `url` with `Accept: application/json` and the page's
   cookies (and any `params:` as fields);
2. the server creates the PaymentIntent and answers with
   `Bridgekit::StripePayment.sheet(…)`;
3. the app presents the sheet; when it closes, the page hears the outcome,
   and after a payment visits `success_url` (or reloads the page).

| Option | Default | Meaning |
|---|---|---|
| `url:` | required | The endpoint that creates the intent. |
| `success_url:` | the page itself | Where the page goes after a payment. |
| `label:` | | The button's text; a block is its content instead. |
| `params:` | `{}` | Hidden fields posted with the request: `{ plan: "pro" }`. |
| `fallback:` | `false` | `true` keeps the form in browsers and app builds without the component, where it posts as an ordinary form: the same action can then redirect to Stripe Checkout (see below). `false` hides it there. |
| `form:` | `{}` | Attributes for the `<form>`. |
| `class:`, `data:`, … | | Passed to the `<button>`. |

`bridgekit--stripe-payment:result` fires on the form with `detail: { status,
error? }`: `completed`, `canceled`, `failed`, `unavailable`, or `redirected`
when the server answered `{ redirect }`. Call `preventDefault()` on it to
stay on the page (to show your own receipt, say), or to show a `failed`
error your own way: otherwise it shows in a native alert. The button is disabled
and the form has `aria-busy` while the request and the sheet are open.

## The endpoint

```ruby
# POST /orders/:id/payment
def create
  order = Current.user.orders.find(params[:order_id])
  return render json: { redirect: order_path(order) } if order.paid?

  intent = Stripe::PaymentIntent.create(
    { amount: order.total_cents, currency: "eur", customer: Current.user.stripe_customer_id,
      automatic_payment_methods: { enabled: true }, metadata: { order_id: order.id } },
    { idempotency_key: "order-#{order.id}-#{order.attempts}" }
  )

  respond_to do |format|
    format.json do
      render json: Bridgekit::StripePayment.sheet(
        publishable_key: Rails.application.credentials.stripe.publishable_key,
        payment_intent: intent,
        customer: Current.user.stripe_customer_id,
        customer_session: Stripe::CustomerSession.create(customer: Current.user.stripe_customer_id,
          components: { mobile_payment_element: { enabled: true, features: { payment_method_save: "enabled",
            payment_method_redisplay: "enabled", payment_method_remove: "enabled" } } }),
        merchant_name: "Agendyo",
        return_url: "agendyo://stripe-redirect",
        apple_pay: { merchant_id: "merchant.com.agendyo", country_code: "ES" },
        google_pay: { country_code: "ES", currency_code: "EUR", test: !Rails.env.production? },
        appearance: { primary: "#4f46e5", corner_radius: 12 }
      )
    end
    # fallback: true, in a browser: Stripe Checkout.
    format.html { redirect_to checkout_session_url(order), allow_other_host: true }
  end
rescue Stripe::StripeError => error
  render json: { error: error.message }, status: :unprocessable_entity
end
```

Fulfil the order on Stripe's `payment_intent.succeeded` **webhook**, not
on the sheet closing: "completed" means the intent was confirmed, and some
methods are still processing then.

`Bridgekit::StripePayment.sheet` takes Stripe's Ruby objects or their
strings (an intent or its client secret, a customer or its id, an
ephemeral key or its secret) and returns the hash the apps read:

| Option | JSON | Meaning |
|---|---|---|
| `publishable_key:` | `publishableKey` | Required. |
| `payment_intent:` / `setup_intent:` | `paymentIntent` / `setupIntent` | One of them: a payment, or saving a method for later. |
| `customer:` + `customer_session:` (or `ephemeral_key:`) | `customer: { id, session \| ephemeralKey }` | The customer's saved methods. |
| `stripe_account:` | `stripeAccount` | A connected account, for direct charges. |
| `merchant_name:` | `merchantName` | Shown in the sheet; the app's name otherwise. |
| `return_url:` | `returnUrl` | iOS: where a bank's page sends the person back (the app's URL scheme). `BridgekitStripe.returnURL` otherwise. |
| `button_label:` | `buttonLabel` | The sheet's pay button. |
| `style:` | `style` | `:automatic` (default), `:light` or `:dark`. |
| `delayed_payment_methods:` | `delayedPaymentMethods` | Allow methods that settle later (SEPA, bank debits). |
| `billing:` | `billing: { name, email, phone, address: { line1, line2, city, state, postal_code, country } }` | Prefilled billing details. |
| `apple_pay:` | `applePay: { merchantId, countryCode }` | iOS: offers Apple Pay. |
| `google_pay:` | `googlePay: { countryCode, currencyCode?, test? }` | Android: offers Google Pay; `test: true` in test mode. |
| `appearance:` | `appearance: { primary, background, text, secondaryText, danger, border, cornerRadius }` | Colours as `"#RRGGBB"` or the name of a colour the app ships; radius in points/dp. |

The endpoint may answer `{ "redirect": "/orders/1" }` instead (nothing to
pay, already paid), and the page goes there; or an error status with
`{ "error": "…" }`, which fires `result` with `failed`.

## Web fallback

Hidden by default. With `fallback: true` the form posts as an ordinary
form in browsers, so the same action can answer HTML with a redirect to a
Stripe Checkout Session, as above.

## Messages

Web → native: `pay` with the sheet's JSON above (camelCase, checked by
`paymentSheet()` in `helpers/stripe.js`).

Native → web, the reply: `{ "status": "completed" }`, `canceled`,
`failed` with `error` (a sheet that couldn't load: payment errors the
person can fix stay in the sheet), or `unavailable`.

## Native rendering

- **iOS:** `PaymentSheet` from `StripePaymentSheet`, presented over the
  page. Apple Pay needs the Apple Pay capability with the merchant id.
  For methods that leave the app, register a URL scheme under URL Types,
  set `BridgekitStripe.returnURL = "agendyo://stripe-redirect"` (or send
  `return_url:`), and hand opened URLs to Stripe from the scene delegate:

  ```swift
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
      for context in URLContexts { BridgekitStripe.handle(context.url) }
  }
  ```

- **Android:** `PaymentSheet` from `com.stripe:paymentsheet`. Stripe
  requires creating it in an activity's `onCreate`, so the library shows it
  from `StripePaymentActivity`, an invisible activity in its manifest;
  nothing to add to the app's. Google Pay needs
  `<meta-data android:name="com.google.android.gms.wallet.api.enabled" android:value="true" />`
  in the app's manifest.

## Install

**iOS:** add the product **BridgekitStripe** from the same package (it
brings `stripe-ios-spm`, from 27.1.0) and register its components:

```swift
import Bridgekit
import BridgekitStripe

Hotwire.registerBridgeComponents(Bridgekit.components + BridgekitStripe.components)
```

**Android:**

```kotlin
implementation("com.github.xkraty.bridgekit:bridgekit-stripe:<tag>")  // brings com.stripe:paymentsheet and connect 24.2.0

Hotwire.registerBridgeComponents(*(Bridgekit.components + BridgekitStripe.components).toTypedArray())
```
