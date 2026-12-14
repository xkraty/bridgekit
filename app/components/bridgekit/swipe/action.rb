module Bridgekit
  class Swipe
    # One action under a Bridgekit::Swipe: its icon (the content, if any)
    # over a short label, on its tone. A link, or a button_to form for a
    # method: other than get, with an optional confirm: (the native dialog
    # in the apps; destructive with tone: :danger). full: true on a leading
    # action makes it the long swipe's.
    class Action < ViewComponent::Base
      TONES = %i[default accent info success warning danger].freeze

      def initialize(label:, href:, method: :get, tone: :default, confirm: nil, full: false, **html_attributes)
        raise ArgumentError, "#{label.inspect} has an unknown tone: #{tone.inspect} (known: #{TONES.join(", ")})" unless TONES.include?(tone.to_sym)

        @label, @href, @http_method = label, href, method.to_sym
        @tone, @confirm, @full = tone.to_sym, confirm, full
        @html_attributes = html_attributes
      end

      def call
        if @http_method == :get
          link_to(body, @href, **@html_attributes, class: classes, data: action_data.merge(confirm_data))
        else
          button_to(@href, method: @http_method, **@html_attributes, class: classes, data: action_data,
                    form: { class: "bridgekit-swipe__form", data: confirm_data }) { body }
        end
      end

      private
        def body
          safe_join([ (tag.span(content, class: "bridgekit-swipe__icon", aria: { hidden: true }) if content?),
                      tag.span(@label) ].compact)
        end

        def classes
          [ "bridgekit-swipe__action", "bridgekit-swipe__action--#{@tone}", @html_attributes[:class] ]
        end

        def action_data
          { "#{Swipe::CONTROLLER}-target": "action", full: (true if @full) }.compact.merge(@html_attributes.fetch(:data, {}).to_h)
        end

        def confirm_data
          return {} unless @confirm

          { turbo_confirm: @confirm, turbo_confirm_destructive: (true if @tone == :danger) }.compact
        end
    end
  end
end
