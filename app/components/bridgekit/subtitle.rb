module Bridgekit
  # A line under the screen's native title: the day an agenda shows, a
  # count. iOS 26+ and Android; earlier iOS shows the title alone. Contract:
  # docs/components/subtitle.md.
  #
  #   <%= render Bridgekit::Subtitle.new(l(@date, format: :long)) %>
  class Subtitle < ViewComponent::Base
    CONTROLLER = "bridgekit--subtitle"

    def initialize(text, **html_attributes)
      @text = text.to_s.strip
      @html_attributes = html_attributes
    end

    def render?
      @text.present?
    end

    def call
      tag.div(hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, text: @text))
    end
  end
end
