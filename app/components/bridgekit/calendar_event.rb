module Bridgekit
  # A button that adds an event to the phone's calendar through the system's
  # own editor, prefilled: the person checks it and taps Add. No calendar
  # permission on iOS 17+ or Android. Contract in
  # docs/components/calendar-event.md.
  #
  #   <%= render Bridgekit::CalendarEvent.new(title: "Haircut with Rita",
  #         starts_at: @booking.starts_at, ends_at: @booking.ends_at,
  #         location: @business.address, ics: booking_path(@booking, format: :ics)) do %>
  #     Add to my calendar
  #   <% end %>
  #
  # With ics:, the element is a link to that .ics file, so browsers download
  # it and the shells open the native editor instead. Without it, the button
  # shows only in a shell that registered "calendar-event".
  class CalendarEvent < ViewComponent::Base
    CONTROLLER = "bridgekit--calendar-event"
    COMPONENT = "calendar-event"

    def initialize(title:, starts_at:, ends_at: nil, all_day: false, location: nil, notes: nil, url: nil,
                   ics: nil, label: nil, **html_attributes)
      raise ArgumentError, "CalendarEvent needs a title" if title.blank?
      raise ArgumentError, "CalendarEvent needs starts_at" if starts_at.nil?
      raise ArgumentError, "CalendarEvent #{title.inspect} ends before it starts" if ends_at && ends_at < starts_at

      @title, @starts_at, @ends_at, @all_day = title, starts_at, ends_at, all_day
      @location, @notes, @url, @ics, @label = location, notes, url, ics, label
      @html_attributes = html_attributes
    end

    def call
      if @ics
        link_to(@ics, **attributes) { text }
      else
        tag.button(type: "button", **attributes) { text }
      end
    end

    # What the native editor gets: ISO 8601 times, or dates for an all-day
    # event (the last day included).
    def event
      {
        title: @title,
        start: moment(@starts_at),
        end: moment(@ends_at || default_end),
        allDay: (true if @all_day),
        location: @location.presence,
        notes: @notes.presence,
        url: @url.presence
      }.compact
    end

    private
      def text
        content.presence || @label || @title
      end

      def moment(value)
        @all_day ? value.to_date.iso8601 : value.to_time.iso8601
      end

      def default_end
        @all_day ? @starts_at : @starts_at + 3600
      end

      def attributes
        own = @html_attributes[:data]
        data = DataAttributes.merge(own, controller: CONTROLLER, action: "#{CONTROLLER}#add", event: event.to_json)
        data = data.merge(bridgekit_requires: DataAttributes.join(COMPONENT, own&.dig(:bridgekit_requires))) unless @ics
        @html_attributes.except(:data).merge(data:)
      end
  end
end
