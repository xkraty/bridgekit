# stripe-onboarding

A button that opens **Stripe Connect's account onboarding** natively, full
screen over the page: Stripe's own screens for business details,
representatives, bank account, identity documents (with the camera) and
terms, localized for every Stripe country. It is Connect's embedded
onboarding component (StripeConnect on iOS, `com.stripe:connect` on
Android), so the connected account never leaves the app, and the server
chooses the account, what to collect and the colours.

| Half | File |
|---|---|
| Rails | `Bridgekit::StripeOnboarding` (`app/components/bridgekit/stripe_onboarding.rb`) |
| Web | `bridgekit--stripe-onboarding` (`app/javascript/bridgekit/controllers/stripe_onboarding_controller.js`) |
| iOS | `StripeOnboardingComponent`, product **BridgekitStripe** (`ios/Sources/BridgekitStripe/StripeOnboardingComponent.swift`) |
| Android | `StripeOnboardingComponent`, module **bridgekit-stripe** (`android/bridgekit-stripe/src/main/java/dev/bridgekit/stripe/StripeOnboardingComponent.kt`) |

Installed with [stripe-payment](stripe-payment.md#install): the same
product and module.

## Markup

```erb
<%= render Bridgekit::StripeOnboarding.new(url: stripe_account_session_path, return_url: payouts_path,
      label: "Set up payouts", class: "btn btn-primary") %>
```

It renders a `<form method="post" action="url">` with a submit button. In
the app, the button:

1. POSTs the form to `url` asking for JSON, with the page's cookies;
2. the server creates an Account Session for the person's connected account
   and answers with `Bridgekit::StripeOnboarding.session(…)`;
3. the app opens the onboarding. An Account Session's secret is single-use
   and short-lived, so whenever Stripe needs a new one the app asks the
   page, which POSTs to `url` again and passes the new secret on;
4. when the person closes it, the page visits `return_url` (or reloads),
   where the server reads the account's state.

| Option | Default | Meaning |
|---|---|---|
| `url:` | required | The endpoint that creates Account Sessions. |
| `return_url:` | the page itself | Where the page goes when the onboarding closes. |
| `label:` | | The button's text; a block is its content instead. |
| `params:` | `{}` | Hidden fields posted with each request. |
| `fallback:` | `false` | `true` keeps the form in browsers, where it posts as an ordinary form: the same action can redirect to an Account Link (Stripe-hosted onboarding). |
| `form:` | `{}` | Attributes for the `<form>`. |
| `class:`, `data:`, … | | Passed to the `<button>`. |

`bridgekit--stripe-onboarding:result` fires with `detail: { status, error? }`:
`exited`, `failed` (the onboarding couldn't load; Stripe showed its own
error), `unavailable`, or `redirected`. `preventDefault()` stays on the page, and replaces the native alert a
`failed` shows (with the server's or Stripe's error) with your own handling.

## The endpoint

```ruby
# POST /stripe/account_session
def create
  account = Current.user.stripe_account_id ||= Stripe::Account.create(
    controller: { stripe_dashboard: { type: "express" }, fees: { payer: "application" },
                  losses: { payments: "application" } },
    country: "ES", email: Current.user.email,
    capabilities: { card_payments: { requested: true }, transfers: { requested: true } }
  ).id.tap { Current.user.save! }

  respond_to do |format|
    format.json do
      session = Stripe::AccountSession.create(account:, components: { account_onboarding: { enabled: true } })
      render json: Bridgekit::StripeOnboarding.session(
        publishable_key: Rails.application.credentials.stripe.publishable_key,
        account_session: session,
        title: "Payouts",
        privacy_policy_url: privacy_url,
        collect: :eventually_due,
        appearance: { primary: "#4f46e5", corner_radius: 12 }
      )
    end
    # fallback: true, in a browser: Stripe-hosted onboarding.
    format.html do
      link = Stripe::AccountLink.create(account:, type: "account_onboarding",
                                        refresh_url: payouts_url, return_url: payouts_url)
      redirect_to link.url, allow_other_host: true
    end
  end
end
```

Create a new Account Session on every request: never cache one. When the
onboarding closes, read `details_submitted`, `charges_enabled`,
`payouts_enabled` (or the capabilities you asked for) on the account, and
listen to `account.updated` webhooks for changes after review.

| Option | JSON | Meaning |
|---|---|---|
| `publishable_key:` | `publishableKey` | Required. The platform's key. |
| `account_session:` | `clientSecret` | Required. An AccountSession or its client secret. |
| `title:` | `title` | The screen's title. |
| `full_terms_of_service_url:`, `recipient_terms_of_service_url:`, `privacy_policy_url:` | same, camelCase | Your own agreements, for accounts where you collect requirements. |
| `skip_terms_of_service_collection:` | `skipTermsOfServiceCollection` | You collect Stripe's terms acceptance yourself. |
| `collect:` | `collect` | `:currently_due` (Stripe's default) or `:eventually_due`. |
| `future_requirements:` | `futureRequirements` | `:omit` or `:include`. |
| `only:` / `exclude:` | `requirements: { only \| exclude }` | Collect only these requirements, or all but these. |
| `appearance:` | `appearance: { primary, background, text, secondaryText, danger, border, cornerRadius }` | As in stripe-payment. |

The endpoint may answer `{ "redirect": "/payouts" }` (the account is
already set up) and the page goes there.

## Web fallback

Hidden by default. With `fallback: true` the form posts as an ordinary
form in browsers, and the action can redirect to an Account Link.

## Messages

Web → native: `present` with the session's JSON above; then `secret`
`{ "clientSecret": "…" }` each time native asks (`null` when the page
couldn't get one: Stripe then shows its error).

Native → web, replies to `present`: `{ "status": "needs-secret" }` any
number of times, then once `{ "status": "exited" }`, `failed` with
`error`, or `unavailable`.

## Native rendering

- **iOS:** `EmbeddedComponentManager` and its
  `AccountOnboardingController`, full screen with Stripe's close button.
  Needs `NSCameraUsageDescription` (Stripe scans identity documents);
  without it the component answers `unavailable` rather than let Stripe's
  assertion stop the app. Stripe sometimes asks the account to sign in to
  Stripe first, in a system browser sheet: for Express-type accounts, or
  unless the Account Session sets `disable_stripe_user_authentication`
  for accounts where you collect requirements.
- **Android:** the same from `com.stripe:connect`. Stripe needs
  `EmbeddedComponentManager.onActivityCreate` in an activity's `onCreate`,
  so the library hosts it in `StripeOnboardingActivity`, an invisible
  activity in its manifest. Nothing to add to the app's.
