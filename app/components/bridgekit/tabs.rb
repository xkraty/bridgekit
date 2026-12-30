module Bridgekit
  # The app's native tab bar, from Rails: up to five tabs, a different menu
  # per state (signed in, admin), or no tab bar at all (a landing or sign-in
  # page). Contract: docs/components/tabs.md.
  #
  #   <%= render Bridgekit::Tabs.new(:main) do |tabs| %>
  #     <% tabs.with_tab title: "Agenda", href: agenda_path, icon: "calendar" %>
  #     <% tabs.with_tab title: "Settings", href: settings_path, icon: "gearshape" %>
  #   <% end %>
  #
  #   <%= render Bridgekit::Tabs.none %>
  #
  # Goes in the layout, so every page says the same menu. The app keeps the
  # menu it has while the name and the tabs' addresses stay the same; another
  # name (or address) starts every tab afresh.
  class Tabs < ViewComponent::Base
    CONTROLLER = "bridgekit--tabs"
    LIMIT = 5

    # No tab bar: one screen, for the pages before someone signs in.
    def self.none(**html_attributes)
      new(:none, **html_attributes)
    end

    def initialize(name = :main, **html_attributes)
      @name = name.to_s
      raise ArgumentError, "the menu needs a name" if @name.blank?

      @html_attributes = html_attributes
      @tabs = []
    end

    def with_tab(title:, href:, icon: nil, ios_icon: icon, android_icon: icon)
      raise ArgumentError, "the menu :none has no tabs" if @name == "none"
      raise ArgumentError, "a tab needs a title" if title.blank?
      raise ArgumentError, "tab #{title.inspect} needs an icon (icon:, or ios_icon: and android_icon:)" if ios_icon.blank? || android_icon.blank?
      raise ArgumentError, "Tabs takes up to #{LIMIT} tabs" if @tabs.size == LIMIT

      @tabs << { title: title.to_s, href:, iosIcon: ios_icon.to_s, androidIcon: android_icon.to_s }
      nil
    end

    # Runs the block, which adds the tabs.
    def before_render
      content
      return if @tabs.any? || @name == "none"

      raise ArgumentError, "the menu #{@name.inspect} has no tabs; for no tab bar, render Bridgekit::Tabs.none"
    end

    def call
      menu = { name: @name, tabs: @tabs.map { |tab| tab.merge(href: helpers.url_for(tab[:href])) } }
      tag.div(hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, menu: menu.to_json))
    end
  end
end
