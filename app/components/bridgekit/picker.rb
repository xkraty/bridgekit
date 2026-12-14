module Bridgekit
  # What TitleMenu and Segments share: a <nav> of Items that is the web
  # fallback, and the source the native control is drawn from.
  #
  # The <nav> carries the bridge controller, so bridgekit.css hides it (and
  # only it) where the app advertises the native component. Browsers and app
  # builds without it keep the web version.
  class Picker < ViewComponent::Base
    # A block given to with_item becomes the item's content (its web label).
    renders_many :items, ->(action: nil, **options) do
      Item.new(target: self.class.bridge_controller, action: item_action(action), **item_options(options))
    end

    # The Stimulus identifier of the bridge controller.
    def self.bridge_controller
      raise NotImplementedError
    end

    def initialize(title: nil, label: nil, **html_attributes)
      @title, @label = title, label
      @html_attributes = html_attributes
    end

    def render?
      items?
    end

    private
      def root_attributes
        data = @html_attributes.fetch(:data, {})

        @html_attributes.merge(
          aria: { label: @label || title }.merge(@html_attributes.fetch(:aria, {})),
          data: data.merge(
            controller: [ self.class.bridge_controller, data[:controller] ].compact.join(" "),
            bridge_title: title
          )
        )
      end

      # The native control's label: the title: given, else the selected item's.
      def title
        @title || items.find(&:selected?)&.title
      end

      def item_action(requested)
        requested
      end

      def item_options(options)
        options
      end
  end
end
