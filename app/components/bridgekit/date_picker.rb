module Bridgekit
  # A date, time or date-and-time field that opens the system's picker in a
  # sheet, with a minute step and the field's min and max. Contract:
  # docs/components/date-picker.md.
  #
  #   <%= form.datetime_field :starts_at, step: 900, data: Bridgekit::DatePicker.data(title: "Starts") %>
  #   <%= form.time_field :opens_at, data: Bridgekit::DatePicker.data(minute_interval: 30) %>
  #   <%= form.date_field :birthday, data: Bridgekit::DatePicker.data %>
  #
  # minute_interval: one of 1, 2, 3, 4, 5, 6, 10, 12, 15, 20, 30 (else the
  # input's step: in seconds, else 1). Browsers keep the plain input.
  #
  # immediate: true, for a date that navigates (jump to a day): on iOS the
  # day tapped is picked and the sheet closes, with no Done. today: names a
  # button that picks today there, such as "Today"; it needs immediate.
  # marks: is a URL with {month} in it ("2026-12") that answers, as JSON, how
  # full each day is, 0 to 1: { "2026-12-30": 0.6 }. The days get a line that
  # full, on iOS with immediate.
  module DatePicker
    CONTROLLER = "bridgekit--date-picker"
    MINUTE_INTERVALS = [ 1, 2, 3, 4, 5, 6, 10, 12, 15, 20, 30 ].freeze

    def self.data(minute_interval: nil, title: nil, immediate: false, today: nil, marks: nil, data: nil)
      if minute_interval && !MINUTE_INTERVALS.include?(minute_interval)
        raise ArgumentError, "minute_interval must divide an hour: #{MINUTE_INTERVALS.join(", ")}"
      end

      raise ArgumentError, "today needs immediate: true" if today && !immediate
      raise ArgumentError, "marks needs immediate: true" if marks && !immediate

      DataAttributes.merge(data, controller: CONTROLLER, action: "click->#{CONTROLLER}#pick",
                                 minute_interval:, title:, immediate: immediate || nil, today:,
                                 marks: marks&.gsub(/%7Bmonth%7D/i, "{month}"))
    end
  end
end
