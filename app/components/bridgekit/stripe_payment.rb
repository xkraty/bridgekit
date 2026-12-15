module Bridgekit
  # A pay button that opens Stripe's native payment sheet (PaymentSheet) in
  # the app: cards, Apple Pay, Google Pay, Link and the methods the
  # PaymentIntent allows, all chosen by the server. Contract:
  # docs/components/stripe-payment.md.
  #
  #   <%= render Bridgekit::StripePayment.new(url: order_payment_path(@order), success_url: order_path(@order),
  #         label: "Pay #{number_to_currency(@order.total)}", class: "btn btn-primary") %>
  #
  # The button POSTs its form to url: asking for JSON; the server creates
  # the PaymentIntent (or SetupIntent) and answers with
  # Bridgekit::StripePayment.sheet(…). The app presents the sheet with it;
  # once paid, the page visits success_url: (or reloads). params: become
  # hidden fields of the request.
  #
  # In browsers and in app builds without the native half the form is
  # hidden, unless fallback: true: then it posts as an ordinary form, and
  # the same action can redirect to Stripe Checkout for the web.
  class StripePayment < ViewComponent::Base
    include StripeSupport::Form

    NAME = "stripe-payment"

    # The JSON url: answers with, in the keys the apps read:
    #
    #   render json: Bridgekit::StripePayment.sheet(
    #     publishable_key: Rails.application.credentials.stripe.publishable_key,
    #     payment_intent: intent,                 # or setup_intent:
    #     customer: customer, ephemeral_key: key, # or customer_session:
    #     merchant_name: "Agendyo", return_url: "agendyo://stripe-redirect",
    #     apple_pay: { merchant_id: "merchant.com.agendyo", country_code: "ES" },
    #     google_pay: { country_code: "ES", currency_code: "EUR", test: !Rails.env.production? },
    #     appearance: { primary: "#4f46e5", corner_radius: 12 })
    #
    # Stripe objects or their strings both work: an intent or its client
    # secret, a customer or its id, an ephemeral key or its secret.
    def self.sheet(publishable_key:, payment_intent: nil, setup_intent: nil, customer: nil, ephemeral_key: nil,
                   customer_session: nil, stripe_account: nil, merchant_name: nil, return_url: nil, button_label: nil,
                   delayed_payment_methods: nil, billing: nil, apple_pay: nil, google_pay: nil, appearance: nil, style: nil)
      raise ArgumentError, "Give payment_intent: or setup_intent:, not both" if payment_intent && setup_intent
      raise ArgumentError, "payment_intent: or setup_intent: is required" unless payment_intent || setup_intent
      raise ArgumentError, "customer: needs ephemeral_key: or customer_session:" if customer && !(ephemeral_key || customer_session)
      raise ArgumentError, "style: is :automatic, :light or :dark" unless style.nil? || %w[automatic light dark].include?(style.to_s)

      StripeSupport.camelize(
        publishable_key: publishable_key.to_s,
        stripe_account: StripeSupport.id(stripe_account),
        payment_intent: StripeSupport.secret(payment_intent),
        setup_intent: StripeSupport.secret(setup_intent),
        customer: customer && { id: StripeSupport.id(customer), ephemeral_key: StripeSupport.secret(ephemeral_key),
                                session: StripeSupport.secret(customer_session) },
        merchant_name:, return_url:, button_label:, style:,
        delayed_payment_methods:,
        billing: billing.presence&.to_h,
        apple_pay: apple_pay.presence&.to_h,
        google_pay: google_pay.presence&.to_h,
        appearance: StripeSupport.appearance(appearance)
      )
    end

    def initialize(url:, label: nil, success_url: nil, params: {}, fallback: false, form: {}, **html_attributes)
      @url, @label, @success_url, @params, @fallback, @form = url, label, success_url, params, fallback, form.to_h
      @html_attributes = html_attributes
    end

    def call
      stripe_form(NAME, "pay", { success_url: @success_url }, fallback: @fallback)
    end
  end
end
