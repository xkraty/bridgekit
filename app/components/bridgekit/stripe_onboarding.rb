module Bridgekit
  # A button that opens Stripe Connect's account onboarding natively
  # (Connect embedded components: Stripe's own screens, full screen, with
  # identity documents through the camera). Contract:
  # docs/components/stripe-onboarding.md.
  #
  #   <%= render Bridgekit::StripeOnboarding.new(url: stripe_account_session_path, return_url: payouts_path,
  #         label: "Set up payouts", class: "btn btn-primary") %>
  #
  # The button POSTs its form to url: asking for JSON; the server creates an
  # Account Session for the person's connected account and answers with
  # Bridgekit::StripeOnboarding.session(…). The same url: is asked again
  # each time Stripe needs a fresh session. When the person leaves the
  # onboarding, the page visits return_url: (or reloads), where the server
  # reads the account's state.
  #
  # Link mode (link: true) needs no Stripe SDK in the app: the server answers
  # with an Account Link (Bridgekit::StripeOnboarding.link), the app opens
  # Stripe's hosted onboarding in its secure browser sheet, and the sheet
  # closes when Stripe's return_url (a page of the app's server) redirects
  # to the app's callback scheme. Best when Stripe carries the connected
  # accounts' losses, since Stripe then runs onboarding in its own browser
  # either way.
  #
  # Hidden in browsers and app builds without the native half, unless
  # fallback: true: then the form posts as an ordinary form, and the same
  # action can redirect to a Stripe-hosted Account Link for the web.
  class StripeOnboarding < ViewComponent::Base
    include StripeSupport::Form

    NAME = "stripe-onboarding"
    LINK = "stripe-link"
    FIELDS = %w[currently_due eventually_due].freeze
    FUTURE = %w[omit include].freeze

    # The JSON url: answers with:
    #
    #   session = Stripe::AccountSession.create(account: current_user.stripe_account_id,
    #     components: { account_onboarding: { enabled: true } })
    #   render json: Bridgekit::StripeOnboarding.session(
    #     publishable_key: Rails.application.credentials.stripe.publishable_key,
    #     account_session: session, title: "Payouts",
    #     privacy_policy_url: privacy_url, collect: :eventually_due)
    #
    # Only account_session: changes between requests; the rest is read the
    # first time.
    def self.session(publishable_key:, account_session:, title: nil, full_terms_of_service_url: nil,
                     recipient_terms_of_service_url: nil, privacy_policy_url: nil, skip_terms_of_service_collection: nil,
                     collect: nil, future_requirements: nil, only: nil, exclude: nil, appearance: nil)
      raise ArgumentError, "collect: is #{FIELDS.join(" or ")}" unless collect.nil? || FIELDS.include?(collect.to_s)
      raise ArgumentError, "future_requirements: is #{FUTURE.join(" or ")}" unless future_requirements.nil? || FUTURE.include?(future_requirements.to_s)
      raise ArgumentError, "Give only: or exclude:, not both" if only && exclude

      StripeSupport.camelize(
        publishable_key: publishable_key.to_s,
        client_secret: StripeSupport.secret(account_session),
        title:, full_terms_of_service_url:, recipient_terms_of_service_url:, privacy_policy_url:,
        skip_terms_of_service_collection:,
        collect:, future_requirements:,
        requirements: (only && { only: Array(only) }) || (exclude && { exclude: Array(exclude) }),
        appearance: StripeSupport.appearance(appearance)
      )
    end

    # Link mode's JSON answer:
    #
    #   link = Stripe::AccountLink.create(account: current_user.stripe_account_id, type: "account_onboarding",
    #     refresh_url: stripe_onboarding_refresh_url, return_url: stripe_onboarding_return_url(app: 1))
    #   render json: Bridgekit::StripeOnboarding.link(link, callback_scheme: "myapp")
    #
    # The return_url's page redirects to "myapp://stripe-link" when app: is
    # set (and to the page otherwise), which closes the sheet.
    def self.link(account_link, callback_scheme:)
      url = account_link.respond_to?(:url) ? account_link.url : (account_link.is_a?(Hash) ? (account_link[:url] || account_link["url"]) : account_link)
      raise ArgumentError, "account_link: give the Account Link or its url" unless url.is_a?(String) && url.match?(%r{\Ahttps?://})
      scheme = callback_scheme.to_s.delete_suffix("://")
      raise ArgumentError, "callback_scheme: is the app's URL scheme, like \"myapp\"" unless scheme.match?(/\A[a-z][a-z0-9+.-]*\z/i) && !%w[http https].include?(scheme.downcase)

      { "link" => url, "callbackScheme" => scheme }
    end

    def initialize(url:, label: nil, return_url: nil, params: {}, fallback: false, link: false, form: {}, **html_attributes)
      @url, @label, @return_url, @params, @fallback, @link, @form = url, label, return_url, params, fallback, link, form.to_h
      @html_attributes = html_attributes
    end

    def call
      stripe_form(@link ? LINK : NAME, "open", { return_url: @return_url }, fallback: @fallback)
    end
  end
end
