module Bridgekit
  # A sign-in button that signs in with Apple or Google natively, then posts
  # the provider's id token to the app's server, which verifies it and signs
  # the person in. Contract: docs/components/sign-in.md.
  #
  #   <%= render Bridgekit::SignIn.new(provider: :apple, url: native_session_path, nonce: sign_in_nonce,
  #         label: "Sign in with Apple", class: "btn btn-apple") %>
  #   <%= render Bridgekit::SignIn.new(provider: :google, url: native_session_path, nonce: sign_in_nonce) do %>
  #     <%= image_tag "google.svg" %> Continue with Google
  #   <% end %>
  #
  # Renders a <form> posting to url: with a submit button (label: or the
  # block). In the app, the button opens the native sheet and the form posts
  # provider, id_token, authorization_code, nonce, and on Apple's first
  # sign-in email, given_name and family_name (nested under scope: when
  # given). nonce: is a random string the server keeps in the session and
  # finds again in the token. Hidden in browsers and in app builds without
  # the native half, so the page keeps its own sign-in for those; Apple's
  # button also hides itself on Android.
  class SignIn < ViewComponent::Base
    PROVIDERS = %i[apple google].freeze
    CONTROLLER = "bridgekit--sign-in"

    def initialize(provider:, url:, label: nil, nonce: nil, scope: nil, form: {}, **html_attributes)
      @provider = provider.to_sym
      raise ArgumentError, "Unknown sign-in provider: #{provider} (known: #{PROVIDERS.join(", ")})" unless PROVIDERS.include?(@provider)

      @url, @label, @nonce, @scope, @form = url, label, nonce, scope, form.to_h
      @html_attributes = html_attributes
    end

    def call
      tag.form(action: @url, method: "post", accept_charset: "UTF-8", **@form.except(:data), data: form_data) do
        safe_join([ authenticity_token, tag.button(type: "submit", **@html_attributes) { content.presence || @label } ].compact)
      end
    end

    private
      def form_data
        own = @form[:data]
        DataAttributes.merge(own, controller: CONTROLLER, action: "submit->#{CONTROLLER}#signIn",
                             provider: @provider.to_s, nonce: @nonce, scope: @scope&.to_s)
                      .merge(bridgekit_requires: DataAttributes.join("sign-in", own&.dig(:bridgekit_requires)))
      end

      def authenticity_token
        return unless helpers.respond_to?(:protect_against_forgery?) && helpers.protect_against_forgery?

        tag.input(type: "hidden", name: helpers.request_forgery_protection_token, value: helpers.form_authenticity_token, autocomplete: "off")
      end
  end
end
