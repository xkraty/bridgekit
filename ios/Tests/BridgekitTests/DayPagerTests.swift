import Foundation
import Testing
@testable import Bridgekit

@MainActor
struct DayPagerTests {
    @Test func movesAcrossMonthsAndYears() {
        #expect(DayPagerDate.adding(1, to: "2026-12-31") == "2027-01-01")
        #expect(DayPagerDate.adding(-1, to: "2028-03-01") == "2028-02-29")
        #expect(DayPagerDate.adding(7, to: "2026-03-27") == "2026-04-03")
    }

    @Test func knowsADate() {
        #expect(DayPagerDate.isDate("2026-12-31"))
        #expect(!DayPagerDate.isDate("2026-13-31"))
        #expect(!DayPagerDate.isDate("today"))
    }

    @Test func putsTheDateInTheAddress() {
        #expect(DayPagerDate.url("https://example.test/days/{date}?scope=team", on: "2026-12-31")?.absoluteString
            == "https://example.test/days/2026-12-31?scope=team")
    }

    @Test func decodesConnect() throws {
        let data = Data(#"{"date":"2026-12-31","url":"https://example.test/{date}","top":212}"#.utf8)
        let connect = try JSONDecoder().decode(DayPagerComponent.Connect.self, from: data)

        #expect(connect.top == 212)
        #expect(connect.date == "2026-12-31")
    }
}
