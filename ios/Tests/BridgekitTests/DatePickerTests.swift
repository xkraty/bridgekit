import Foundation
import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct DatePickerTests {
    let madrid = TimeZone(identifier: "Europe/Madrid")!

    @Test func decodesThePickMessage() throws {
        let request = try #require(message("date-picker", "pick",
            #"{"mode":"datetime","value":"2026-12-11T09:15","min":"2026-12-01T00:00","minuteInterval":15,"clearable":true}"#).data() as DatePick.Request?)
        #expect(request.mode == "datetime")
        #expect(request.minuteInterval == 15)
        #expect(request.clearable == true)
        #expect(request.max == nil)
    }

    @Test func readsAndWritesTheInputsFormats() throws {
        let date = try #require(DatePick.date(from: "2026-12-11T09:15", mode: "datetime", timeZone: madrid))
        #expect(DatePick.string(from: date, mode: "datetime", timeZone: madrid) == "2026-12-11T09:15")
        #expect(DatePick.string(from: date, mode: "date", timeZone: madrid) == "2026-12-11")
        #expect(DatePick.string(from: date, mode: "time", timeZone: madrid) == "09:15")

        let seconds = try #require(DatePick.date(from: "2026-12-11T09:15:30", mode: "datetime", timeZone: madrid))
        #expect(DatePick.string(from: seconds, mode: "datetime", timeZone: madrid) == "2026-12-11T09:15")
    }

    @Test func aTimeAloneIsThatTimeToday() throws {
        let today = try #require(DatePick.date(from: "2026-12-11", mode: "date", timeZone: madrid))
        let time = try #require(DatePick.date(from: "18:30", mode: "time", timeZone: madrid, today: today))
        #expect(DatePick.string(from: time, mode: "datetime", timeZone: madrid) == "2026-12-11T18:30")
    }

    @Test func nothingOrNonsenseIsNoDate() {
        #expect(DatePick.date(from: nil, mode: "date") == nil)
        #expect(DatePick.date(from: "", mode: "date") == nil)
        #expect(DatePick.date(from: "11/12/2026", mode: "date") == nil)
    }

    @Test func theStepMustDivideAnHour() {
        #expect(DatePick.minuteInterval(15) == 15)
        #expect(DatePick.minuteInterval(7) == 1)
        #expect(DatePick.minuteInterval(60) == 1)
        #expect(DatePick.minuteInterval(nil) == 1)
    }

    @Test func theSheetIsSetUpFromTheRequest() {
        let request = DatePick.Request(mode: "time", value: "09:15", minuteInterval: 15, title: "Opens", clearable: true)
        let sheet = DatePick.Sheet(request: request) { _ in }

        #expect(sheet.picker.datePickerMode == .time)
        #expect(sheet.picker.minuteInterval == 15)
        #expect(sheet.title == "Opens")
        #expect(sheet.navigationItem.rightBarButtonItems?.count == 2)
    }
}
