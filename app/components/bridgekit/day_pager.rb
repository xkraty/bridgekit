module Bridgekit
  # Days to swipe between, under a header of the page's own that stays put (a
  # week to pick from, a month). In the apps each day is a native page with a
  # web view of its own, the days either side loaded ahead. Contract:
  # docs/components/day-pager.md.
  #
  #   <%= tag.div data: Bridgekit::DayPager.data(date: @day, url: day_path("{date}")) do %>
  #     <%= link_to "31", agenda_path(day: "2026-12-31"), data: Bridgekit::DayPager.show("2026-12-31") %>
  #     <%= tag.div data: Bridgekit::DayPager.page do %>…the day, for browsers…<% end %>
  #   <% end %>
  #
  # url: is one day's page, with {date} where its ISO date goes (escaped or
  # not). It renders the day alone: no title, no header, no navigation.
  module DayPager
    CONTROLLER = "bridgekit--day-pager"
    PLACEHOLDER = "{date}"

    # On the element around the header and the day.
    def self.data(date:, url:, data: nil)
      url = url.to_s.gsub(/%7Bdate%7D/i, PLACEHOLDER)
      raise ArgumentError, "url needs #{PLACEHOLDER} where the day goes" unless url.include?(PLACEHOLDER)

      DataAttributes.merge(data, controller: CONTROLLER, date: date.to_date.iso8601, url:)
    end

    # On the element whose place the native days take, last in the header's
    # parent: browsers, and app builds without the component, show it.
    def self.page(data: nil)
      (data || {}).merge("#{CONTROLLER}-target": "page")
    end

    # On a link to a day, or a date field without date.
    def self.show(date = nil, on: nil, data: nil)
      on ||= date ? "click" : "change"
      data = DataAttributes.merge(data, controller: nil, action: "#{on}->#{CONTROLLER}#show")
      date ? data.merge("#{CONTROLLER}-date-param": date.to_date.iso8601) : data
    end
  end
end
