module Bridgekit
  # A short message as a native toast: a Rails flash, a "Saved". Contract:
  # docs/components/toast.md.
  #
  #   <%= render Bridgekit::Toast.new(message: notice) %>
  #   <%= render Bridgekit::Toast.new(message: alert, style: :error, haptic: :error) %>
  #
  # Renders nothing for a blank message. Otherwise a role="status" element
  # with the message (or the block) is the web flash in browsers; in a shell
  # with the component it is hidden (bridgekit.css) and toasted once.
  class Toast < ViewComponent::Base
    CONTROLLER = "bridgekit--toast"
    STYLES = %i[default error].freeze
    DURATIONS = 1..10

    def initialize(message: nil, style: :default, duration: 4, haptic: nil, tag: :div, **html_attributes)
      raise ArgumentError, "Unknown toast style: #{style.inspect} (known: #{STYLES.join(", ")})" unless STYLES.include?(style.to_sym)
      raise ArgumentError, "A toast lasts #{DURATIONS} seconds, got #{duration.inspect}" unless DURATIONS.cover?(duration)

      @message, @style, @duration, @haptic, @tag = message, style.to_sym, duration, haptic, tag
      @html_attributes = html_attributes
    end

    def render?
      @message.present? || content?
    end

    def call
      content_tag(@tag, content.presence || @message, role: "status", **attributes)
    end

    private
      def attributes
        data = @html_attributes[:data]
        data = Haptic.data(@haptic, on: :connect, data:) if @haptic
        data = DataAttributes.merge(data, controller: CONTROLLER, message: @message.presence, style: @style, duration: @duration)
        { id: DataAttributes.fresh_id("toast") }.merge(@html_attributes, data:)
      end
  end
end
