module Bridgekit
  # Asks the OS for its App Store / Google Play rating prompt, which the OS
  # may or may not show. Contract: docs/components/review.md.
  #
  #   <%= render Bridgekit::Review.new %>    on a page where a rating is welcome
  #   <%= link_to "Rate us", "#", data: Bridgekit::Review.data %>   on a tap instead
  #
  # The element asks once when it appears; the native side asks at most once
  # per app launch, and each OS keeps its own quota on top.
  class Review < ViewComponent::Base
    CONTROLLER = "bridgekit--review"

    # The data: hash that makes a tap on an element of the app's ask.
    def self.data(data: nil)
      DataAttributes.merge(data, controller: CONTROLLER, action: "click->#{CONTROLLER}#request")
    end

    def initialize(**html_attributes)
      @html_attributes = html_attributes
    end

    def call
      tag.div(id: DataAttributes.fresh_id("review"), hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, on_connect: true))
    end
  end
end
