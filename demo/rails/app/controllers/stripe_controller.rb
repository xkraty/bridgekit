# The server side of the stripe-payment and stripe-onboarding pages: what a
# real app's endpoints do, with the demo's test keys (StripeDemo). Each
# action answers the app with JSON, and a browser (the buttons render with
# fallback: true) with a redirect to Stripe's hosted page.
class StripeController < ApplicationController
  PRICE = 1200 # €12.00
  # The demo apps' URL scheme (iOS Info.plist, Android manifest).
  CALLBACK_SCHEME = "bridgekit-demo"

  rescue_from StripeDemo::Error do |error|
    respond_to do |format|
      format.json { render json: { error: error.message }, status: :unprocessable_entity }
      format.html { redirect_back_or_to root_path, alert: error.message }
    end
  end

  # stripe-payment's url:. The app gets the sheet's configuration; a
  # browser goes to Stripe Checkout.
  def payment
    respond_to do |format|
      format.json do
        intent = StripeDemo.post("/v1/payment_intents", amount: PRICE, currency: "eur",
                                 description: "bridgekit demo", "automatic_payment_methods[enabled]": true)
        session[:stripe_payment_intent] = intent["id"]
        render json: Bridgekit::StripePayment.sheet(
          publishable_key: StripeDemo.publishable_key,
          payment_intent: intent["client_secret"],
          merchant_name: "bridgekit demo",
          return_url: "bridgekit-demo://stripe-redirect",
          button_label: "Pay €12.00",
          google_pay: { country_code: "ES", currency_code: "EUR", test: true },
          appearance: { primary: "#4f46e5", corner_radius: 10 }
        )
      end
      format.html do
        checkout = StripeDemo.post("/v1/checkout/sessions",
          mode: "payment", success_url: component_url("stripe-payment", paid: 1), cancel_url: component_url("stripe-payment"),
          line_items: [ { quantity: 1, price_data: { currency: "eur", unit_amount: PRICE, product_data: { name: "bridgekit demo" } } } ])
        redirect_to checkout["url"], allow_other_host: true
      end
    end
  end

  # The two kinds of connected account the onboarding page compares.
  # stripe: Stripe collects the details and carries losses (Managed Risk);
  # Stripe makes the person sign in, and onboarding runs in its browser.
  # platform: the platform collects the details and carries losses, so
  # onboarding runs in the app's own sheet with Stripe's sign-in turned off.
  # Stripe needs the platform profile to allow it.
  ACCOUNTS = {
    "stripe" => { stripe_dashboard: { type: "express" }, fees: { payer: "application" }, losses: { payments: "stripe" } },
    "platform" => { stripe_dashboard: { type: "none" }, fees: { payer: "application" }, losses: { payments: "application" },
                    requirement_collection: "application" }
  }.freeze

  # stripe-onboarding's url:, asked for each Account Session. The demo makes
  # a test connected account of each kind the first time and keeps its id in
  # the session.
  def account_session
    risk = ACCOUNTS.key?(params[:risk]) ? params[:risk] : "stripe"
    account = connected_account(risk)
    onboarding = { enabled: true }
    onboarding[:features] = { disable_stripe_user_authentication: true } if risk == "platform"

    respond_to do |format|
      format.json do
        account_session = StripeDemo.post("/v1/account_sessions", account:, components: { account_onboarding: onboarding })
        render json: Bridgekit::StripeOnboarding.session(
          publishable_key: StripeDemo.publishable_key,
          account_session: account_session["client_secret"],
          title: "Get paid",
          collect: :eventually_due,
          appearance: { primary: "#4f46e5", corner_radius: 10 }
        )
      end
      format.html do
        link = StripeDemo.post("/v1/account_links", account:, type: "account_onboarding",
                               refresh_url: component_url("stripe-onboarding"), return_url: component_url("stripe-onboarding"))
        redirect_to link["url"], allow_other_host: true
      end
    end
  end

  # stripe-onboarding's url: in link mode, for the Stripe-risk account: the
  # app opens Stripe's hosted onboarding (an Account Link) in its secure
  # browser sheet, with no Stripe SDK. A browser goes to the same link.
  def account_link
    respond_to do |format|
      format.json { render json: Bridgekit::StripeOnboarding.link(new_account_link(app: true), callback_scheme: CALLBACK_SCHEME) }
      format.html { redirect_to new_account_link(app: false)["url"], allow_other_host: true }
    end
  end

  # The Account Link's refresh_url: links are single-use and expire within
  # minutes, so Stripe sends the person here for a new one.
  def refresh_account_link
    redirect_to new_account_link(app: params[:app].present?)["url"], allow_other_host: true
  end

  # The Account Link's return_url. In the app's sheet it redirects to the
  # app's scheme, which closes the sheet; the page then reloads itself.
  def return_from_account_link
    if params[:app].present?
      redirect_to "#{CALLBACK_SCHEME}://stripe-link", allow_other_host: true
    else
      redirect_to component_path("stripe-onboarding")
    end
  end

  # Forgets the demo's connected accounts, to onboard new ones.
  def reset_account
    session.delete(:stripe_accounts)
    redirect_to component_path("stripe-onboarding"), notice: "A new account will be made next time"
  end

  private
    def connected_account(risk)
      accounts = session[:stripe_accounts] ||= {}
      accounts[risk] ||= StripeDemo.post("/v1/accounts",
        country: "ES", email: "demo@example.com", controller: ACCOUNTS[risk],
        capabilities: { card_payments: { requested: true }, transfers: { requested: true } })["id"]
    end

    def new_account_link(app:)
      back = app ? { app: 1 } : {}
      StripeDemo.post("/v1/account_links", account: connected_account("stripe"), type: "account_onboarding",
                      refresh_url: stripe_account_link_refresh_url(back), return_url: stripe_account_link_return_url(back))
    end
end
