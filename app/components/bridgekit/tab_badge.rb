module Bridgekit
  # A badge on one of the app's native tabs, from any page: "3" on the
  # Requests tab. Tabs are counted from 0 in the order the app declares
  # them. The badge stays until a page sets it again; value: nil, 0 or ""
  # clears it. Contract: docs/components/tab-badge.md.
  #
  #   <%= render Bridgekit::TabBadge.new(tab: 1, value: Current.user.pending_bookings.count) %>
  class TabBadge < ViewComponent::Base
    CONTROLLER = "bridgekit--tab-badge"

    def initialize(tab:, value: nil, **html_attributes)
      raise ArgumentError, "tab: is the tab's index from 0, not #{tab.inspect}" unless tab.is_a?(Integer) && tab >= 0

      @tab = tab
      @value = value.to_s.strip
      @value = "" if @value == "0"
      @html_attributes = html_attributes
    end

    def call
      tag.div(hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, tab: @tab, value: @value))
    end
  end
end
