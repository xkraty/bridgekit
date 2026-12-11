import EventKit
import Foundation
import Testing
@testable import Bridgekit

@MainActor
struct CalendarEventTests {
    private func request(_ json: String) throws -> CalendarEditor.Request {
        try JSONDecoder().decode(CalendarEditor.Request.self, from: Data(json.utf8))
    }

    @Test func readsIsoTimesAnHourLongByDefault() throws {
        let dates = try #require(try request(#"{"title":"Haircut","start":"2026-12-11T15:30:00+01:00"}"#).dates)
        #expect(dates.start == Date(timeIntervalSince1970: 1_796_999_400))
        #expect(dates.end == dates.start.addingTimeInterval(3600))
    }

    @Test func takesFractionsAndIgnoresAnEndBeforeTheStart() throws {
        let dates = try #require(try request(#"{"title":"Haircut","start":"2026-12-11T14:30:00.000Z","end":"2026-12-11T13:00:00Z"}"#).dates)
        #expect(dates.start == Date(timeIntervalSince1970: 1_796_999_400))
        #expect(dates.end == dates.start)
    }

    @Test func allDayDatesAreLocalMidnights() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        let date = try #require(CalendarEditor.date("2026-12-24", allDay: true, calendar: calendar))
        #expect(calendar.dateComponents([.year, .month, .day, .hour], from: date) == DateComponents(year: 2026, month: 12, day: 24, hour: 0))
    }

    @Test func anUnreadableStartIsNoEvent() throws {
        #expect(try request(#"{"title":"Haircut","start":"tomorrow"}"#).dates == nil)
    }

    @Test func buildsThePrefilledEvent() throws {
        let store = EKEventStore()
        let event = try #require(CalendarEditor.event(for: try request(
            #"{"title":"Haircut","start":"2026-12-11T15:30:00+01:00","location":"Via Roma 1","notes":"Bring the card","url":"https://example.test/b/1"}"#
        ), in: store))
        #expect(event.title == "Haircut")
        #expect(event.location == "Via Roma 1")
        #expect(event.notes == "Bring the card")
        #expect(event.url == URL(string: "https://example.test/b/1"))
        #expect(!event.isAllDay)
    }

    @Test func aMessageWithoutAStartIsCancelled() async throws {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = CalendarEventComponent(destination: screen, delegate: bridge)
        defer { withExtendedLifetime(bridge) {} }

        component.didReceive(message: message("calendar-event", "add", #"{"title":"Haircut"}"#))
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(bridge.replies.last?.jsonData == #"{"status":"cancelled"}"#)
    }
}
