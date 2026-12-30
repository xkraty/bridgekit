require "test_helper"

module Bridgekit
  class DatePickerTest < ActiveSupport::TestCase
    test "opens the picker on a tap" do
      assert_equal({ controller: "bridgekit--date-picker", action: "click->bridgekit--date-picker#pick" }, DatePicker.data)
    end

    test "sends the minute step and title, keeping the field's own data" do
      data = DatePicker.data(minute_interval: 15, title: "Starts", data: { controller: "slot", action: "change->slot#refresh" })

      assert_equal "bridgekit--date-picker slot", data[:controller]
      assert_equal "click->bridgekit--date-picker#pick change->slot#refresh", data[:action]
      assert_equal 15, data[:"bridgekit--date-picker-minute-interval-value"]
      assert_equal "Starts", data[:"bridgekit--date-picker-title-value"]
    end

    test "a tap picks the day, with a button for today" do
      data = DatePicker.data(immediate: true, today: "Oggi")

      assert_equal true, data[:"bridgekit--date-picker-immediate-value"]
      assert_equal "Oggi", data[:"bridgekit--date-picker-today-value"]
    end

    test "refuses today without immediate" do
      assert_raises(ArgumentError) { DatePicker.data(today: "Oggi") }
    end

    test "marks keeps the month's place in the URL" do
      assert_equal "/months/{month}", DatePicker.data(immediate: true, marks: "/months/%7Bmonth%7D")[:"bridgekit--date-picker-marks-value"]
      assert_raises(ArgumentError) { DatePicker.data(marks: "/months/{month}") }
    end

    test "refuses a step that doesn't divide an hour" do
      assert_raises(ArgumentError) { DatePicker.data(minute_interval: 7) }
    end
  end
end
