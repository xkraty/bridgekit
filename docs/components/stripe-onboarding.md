# stripe-onboarding

A button that opens **Stripe Connect's account onboarding** natively, full
screen over the page: Stripe's own screens for business details,
representatives, bank account, identity documents (with the camera) and
terms, localized for every Stripe country. It is Connect's embedded
onboarding component (StripeConnect on iOS, `com.stripe:connect` on
Android), and the server chooses the account, what to collect and the
colours.

**Which mode.** Where your platform collects the account's requirements
(and so carries its losses), the onboarding stays in the app's own sheet,
with Stripe's sign-in turned off (`disable_stripe_user_authentication`).
Where Stripe does (Express accounts, Stripe's Managed Risk), Stripe makes
the person sign in and runs the whole onboarding on its own site in a
browser sheet anyway: use [link mode](#link-mode) then, which opens the
same Stripe-hosted page with no Stripe SDK in the app.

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
                  losses: { payments: "stripe" } },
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

## Link mode

`link: true` opens Stripe-hosted onboarding (an Account Link) in the app's
secure browser sheet: `ASWebAuthenticationSession` on iOS (ephemeral, so
no "wants to sign in" question), a Custom Tab on Android. It lives in the
core library as the `stripe-link` component (`StripeLinkComponent` on iOS
and Android), so the app needs neither BridgekitStripe nor bridgekit-stripe.

```erb
<%= render Bridgekit::StripeOnboarding.new(url: stripe_account_link_path, link: true,
      return_url: payouts_path, label: "Set up payouts", fallback: true, class: "btn btn-primary") %>
```

```ruby
# POST /stripe/account_link
def create
  respond_to do |format|
    format.json { render json: Bridgekit::StripeOnboarding.link(account_link(app: true), callback_scheme: "myapp") }
    format.html { redirect_to account_link(app: false).url, allow_other_host: true }
  end
end

# GET /stripe/account_link/refresh: links are single-use and expire within minutes.
def refresh
  redirect_to account_link(app: params[:app].present?).url, allow_other_host: true
end

# GET /stripe/account_link/return: in the app, the app's scheme closes the sheet.
def show
  redirect_to params[:app].present? ? "myapp://stripe-link" : payouts_path, allow_other_host: true
end

private
  def account_link(app:)
    back = app ? { app: 1 } : {}
    Stripe::AccountLink.create(account: Current.user.stripe_account_id, type: "account_onboarding",
                               refresh_url: refresh_stripe_account_link_url(back),
                               return_url: stripe_account_link_return_url(back))
  end
```

Stripe only takes http(s) return URLs, hence the return page that
redirects to the app's scheme. `Bridgekit::StripeOnboarding.link` takes an
AccountLink or its url and answers `{ "link": "https://connect.stripe.com/…",
"callbackScheme": "myapp" }` (or `{ "redirect": … }`).

- **iOS** needs no URL type: the sheet itself watches for the scheme.
- **Android** routes the scheme to bridgekit's return activity, which
  brings the app back and closes the tab:

  ```xml
  <activity android:name="dev.bridgekit.StripeLinkReturnActivity" android:exported="true"
      android:theme="@android:style/Theme.Translucent.NoTitleBar">
    <intent-filter>
      <action android:name="android.intent.action.VIEW" />
      <category android:name="android.intent.category.DEFAULT" />
      <category android:name="android.intent.category.BROWSABLE" />
      <data android:scheme="myapp" android:host="stripe-link" />
    </intent-filter>
  </activity>
  ```

Messages: web → native `open` `{ url, callbackScheme }`; the reply is
`{ status: "returned" | "closed" | "failed" | "unavailable", error? }`.
On Android, closing the tab and finishing both answer `returned` (the app
is back in front). After `returned` or `closed` the page visits
`return_url` (or reloads) and the server reads the account.
`bridgekit--stripe-link:result` fires first, cancelable, like
`bridgekit--stripe-onboarding:result`.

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
