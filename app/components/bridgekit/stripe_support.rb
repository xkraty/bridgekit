module Bridgekit
  # What Bridgekit::StripePayment and Bridgekit::StripeOnboarding share: the
  # button's form, and the JSON the server's endpoint answers with. Takes
  # Stripe's Ruby objects or plain strings, so the gem doesn't depend on the
  # stripe gem.
  module StripeSupport
    # The appearance keys the apps read, in the server's snake_case. Colours
    # are "#RRGGBB" (or "#RRGGBBAA") or the name of a colour the app ships.
    APPEARANCE = %i[primary background text secondary_text danger border corner_radius].freeze

    module_function

    # A secret out of a Stripe object (client_secret, secret) or a string.
    def secret(value)
      return if value.nil?
      return value.client_secret if value.respond_to?(:client_secret)
      return value.secret if value.respond_to?(:secret)

      value.to_s.presence
    end

    # An id out of a Stripe object or a string.
    def id(value)
      return if value.nil?

      (value.respond_to?(:id) ? value.id : value).to_s.presence
    end

    def appearance(value)
      return if value.blank?

      hash = value.to_h.symbolize_keys
      unknown = hash.keys - APPEARANCE
      raise ArgumentError, "Unknown appearance keys: #{unknown.join(", ")} (known: #{APPEARANCE.join(", ")})" if unknown.any?

      camelize(hash)
    end

    # { secondary_text: "#666" } → { "secondaryText" => "#666" }, nils dropped, deeply.
    def camelize(value)
      case value
      when Hash then value.each_with_object({}) { |(key, item), out| out[key.to_s.camelize(:lower)] = camelize(item) unless item.nil? }
      when Array then value.map { |item| camelize(item) }
      when Symbol then value.to_s
      else value
      end
    end

    # The <form> both buttons render: posts to url: (as JSON in the app,
    # as a page in browsers), with the authenticity token and a submit button.
    module Form
      private
        def stripe_form(name, action, values, fallback:)
          own = @form[:data]
          data = DataAttributes.merge(own, controller: "bridgekit--#{name}", action: "submit->bridgekit--#{name}##{action}", **values)
          data = data.merge(bridgekit_requires: DataAttributes.join(name, own&.dig(:bridgekit_requires))) unless fallback
          tag.form(action: @url, method: "post", accept_charset: "UTF-8", **@form.except(:data), data:) do
            safe_join([ authenticity_token, content_for_fields, tag.button(type: "submit", **@html_attributes) { content.presence || @label } ].compact)
          end
        end

        # Hidden fields posted with the request: the order, the plan…
        def content_for_fields
          return if @params.blank?

          safe_join(@params.to_h.map { |name, value| tag.input(type: "hidden", name: name, value: value, autocomplete: "off") })
        end

        def authenticity_token
          return unless helpers.respond_to?(:protect_against_forgery?) && helpers.protect_against_forgery?

          tag.input(type: "hidden", name: helpers.request_forgery_protection_token, value: helpers.form_authenticity_token, autocomplete: "off")
        end
    end
  end
end
