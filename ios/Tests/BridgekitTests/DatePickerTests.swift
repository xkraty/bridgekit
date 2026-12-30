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

    @Test func theCalendarAsksOnceForEachMonthAndMarksItsDays() throws {
        guard #available(iOS 16.0, *) else { return }
        let request = DatePick.Request(mode: "date", value: "2026-12-11", immediate: true, marks: true)
        var replies: [DatePick.Reply] = []
        let sheet = DatePick.Sheet(request: request) { replies.append($0) }
        let calendar = UICalendarView()

        sheet.askForMarks(of: DateComponents(year: 2026, month: 12))
        sheet.askForMarks(of: DateComponents(year: 2026, month: 12))
        sheet.askForMarks(of: DateComponents(year: 2027, month: 1))
        #expect(replies.map(\.status) == ["month", "month"])
        #expect(replies.map(\.value) == ["2026-12", "2027-01"])

        sheet.mark(["2026-12-30": 0.6])
        #expect(sheet.calendarView(calendar, decorationFor: DateComponents(year: 2026, month: 12, day: 30)) != nil)
        #expect(sheet.calendarView(calendar, decorationFor: DateComponents(year: 2026, month: 12, day: 29)) == nil)
    }

    @Test func thePageLanguageKeepsThePhonesRegion() {
        let phone = Locale(identifier: "en_US")
        #expect(DatePick.locale("it", current: phone).identifier == "it_US")
        #expect(DatePick.locale("pt-BR", current: phone).identifier == "pt_BR")
        #expect(DatePick.locale(nil, current: phone) == phone)
    }

    @Test func todayMustBeWithinTheBounds() {
        let today = Date()
        let tomorrow = today.addingTimeInterval(2 * 86400)
        #expect(DatePick.allowed(today, min: nil, max: nil))
        #expect(DatePick.allowed(today, min: today, max: today))
        #expect(!DatePick.allowed(today, min: tomorrow, max: nil))
        #expect(!DatePick.allowed(tomorrow, min: nil, max: today))
    }

    @available(iOS 16.0, *)
    @Test func immediateHasTodayInsteadOfDone() {
        let request = DatePick.Request(mode: "date", value: "2026-12-11", locale: "it", immediate: true, today: "Oggi")
        let sheet = DatePick.Sheet(request: request) { _ in }

        #expect(sheet.navigationItem.rightBarButtonItems?.map(\.title) == ["Oggi"])
    }

    @available(iOS 16.0, *)
    @Test func tappingADayAnswersIt() {
        var answer: DatePick.Reply?
        let sheet = DatePick.Sheet(request: DatePick.Request(mode: "date", value: "2026-12-11", immediate: true)) { answer = $0 }
        sheet.dateSelection(UICalendarSelectionSingleDate(delegate: nil), didSelectDate: DateComponents(year: 2027, month: 1, day: 7))

        #expect(answer == DatePick.Reply(status: "picked", value: "2027-01-07"))
    }

    @Test func theSheetIsTallerThanItsCalendar() {
        let sheet = DatePick.Sheet(request: DatePick.Request(mode: "date", value: "2026-08-11")) { _ in }
        let navigation = sheet.wrapped()
        navigation.view.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        navigation.view.layoutIfNeeded()

        #expect(sheet.height(in: navigation) > sheet.picker.sizeThatFits(CGSize(width: 374, height: 0)).height + 44)
    }
}
