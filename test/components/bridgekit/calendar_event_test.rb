require "test_helper"

module Bridgekit
  class CalendarEventTest < ViewComponent::TestCase
    STARTS = Time.utc(2026, 12, 11, 15, 30)

    test "renders a button the calendar-event controller owns, shown only in the shells" do
      render_inline CalendarEvent.new(title: "Haircut", starts_at: STARTS)

      assert_selector "button[type='button'][data-controller='bridgekit--calendar-event'][data-action='bridgekit--calendar-event#add']", text: "Haircut"
      assert_selector "button[data-bridgekit-requires='calendar-event']"
    end

    test "with ics: it is a link to the file, shown everywhere" do
      render_inline(CalendarEvent.new(title: "Haircut", starts_at: STARTS, ics: "/bookings/1.ics")) { "Add to my calendar" }

      assert_selector "a[href='/bookings/1.ics'][data-controller='bridgekit--calendar-event']", text: "Add to my calendar"
      assert_no_selector "a[data-bridgekit-requires]"
    end

    test "sends ISO times, an hour long by default" do
      render_inline CalendarEvent.new(title: "Haircut", starts_at: STARTS, location: "Via Roma 1", notes: "", url: "https://example.test/b/1")

      event = JSON.parse(page.find("button")["data-bridgekit--calendar-event-event-value"])
      assert_equal({ "title" => "Haircut", "start" => "2026-12-11T15:30:00Z", "end" => "2026-12-11T16:30:00Z",
                     "location" => "Via Roma 1", "url" => "https://example.test/b/1" }, event)
    end

    test "an all-day event sends dates, the last day included" do
      render_inline CalendarEvent.new(title: "Closed", starts_at: Date.new(2026, 12, 24), ends_at: Date.new(2026, 12, 26), all_day: true)

      event = JSON.parse(page.find("button")["data-bridgekit--calendar-event-event-value"])
      assert_equal({ "title" => "Closed", "start" => "2026-12-24", "end" => "2026-12-26", "allDay" => true }, event)
    end

    test "keeps the caller's controllers and attributes" do
      render_inline CalendarEvent.new(title: "Haircut", starts_at: STARTS, class: "btn", data: { controller: "tooltip" })

      assert_selector "button.btn[data-controller='bridgekit--calendar-event tooltip']"
    end

    test "refuses an event that ends before it starts" do
      assert_raises(ArgumentError) { CalendarEvent.new(title: "Haircut", starts_at: STARTS, ends_at: STARTS - 60) }
      assert_raises(ArgumentError) { CalendarEvent.new(title: "", starts_at: STARTS) }
    end
  end
end
