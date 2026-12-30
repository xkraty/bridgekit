//
//  DayPagerComponent.swift
//  Bridgekit
//
//  The native half of "day-pager": days to swipe between, as native pages
//  under a header the page draws. The web half is bridgekit--day-pager (its
//  data written by Bridgekit::DayPager); contract in
//  docs/components/day-pager.md.
//
//  Web → native:
//    "connect"    { date, url, top }  url has {date} where the day goes
//    "layout"     { top }
//    "show"       { date }
//    "disconnect"
//  Native → web, as the reply to "connect", for every day that settles:
//    { date }
//
//  The days outlive a reload of the page that asked for them: "disconnect"
//  takes them off only when no "connect" follows, so saving a form or
//  switching a segment doesn't blink. A page that connects again gets the
//  day on screen, and the days load again in place.
//

import HotwireNative
import UIKit

public final class DayPagerComponent: BridgeComponent {
    override public nonisolated class var name: String { "day-pager" }

    struct Connect: Decodable {
        let date: String
        let url: String
        let top: Double
    }

    private struct Layout: Decodable {
        let top: Double
    }

    private struct Day: Codable {
        let date: String
    }

    /// How long a page may take to come back before its days go.
    private static let grace: TimeInterval = 1

    private weak var pager: DayPagerViewController?
    private var leaving: DispatchWorkItem?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let data: Connect = message.data() else { return }
            connect(data)
        case "layout":
            guard let data: Layout = message.data() else { return }
            pager?.top = data.top
        case "show":
            guard let data: Day = message.data() else { return }
            pager?.go(to: data.date)
        case "disconnect":
            leave()
        default:
            logger.warning("Unknown day-pager event: \(message.event)")
        }
    }

    private func connect(_ data: Connect) {
        leaving?.cancel()
        guard let viewController, DayPagerDate.isDate(data.date) else { return }

        if let pager {
            pager.top = data.top
            pager.show(template: data.url)
        } else {
            let pager = DayPagerViewController(template: data.url, date: data.date, top: data.top)
            pager.onSettle = { [weak self] in self?.reply(to: "connect", with: Day(date: $0)) }
            pager.install(in: viewController)
            self.pager = pager
        }
        if let pager { reply(to: "connect", with: Day(date: pager.date)) }
    }

    private func leave() {
        leaving?.cancel()
        let work = DispatchWorkItem { [weak self] in
            // Behind another screen the days stay for the way back.
            guard let self, viewController?.viewIfLoaded?.window != nil else { return }
            pager?.uninstall()
        }
        leaving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.grace, execute: work)
    }
}

/// ISO dates ("2026-12-31") and the few sums the pager needs, in UTC so a day
/// is always 24 hours.
enum DayPagerDate {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }()

    static func isDate(_ text: String) -> Bool {
        formatter.date(from: text) != nil
    }

    static func adding(_ days: Int, to date: String) -> String {
        guard let day = formatter.date(from: date), let moved = calendar.date(byAdding: .day, value: days, to: day) else { return date }
        return formatter.string(from: moved)
    }

    /// The day's page: the date in place of {date}.
    static func url(_ template: String, on date: String) -> URL? {
        URL(string: template.replacingOccurrences(of: "{date}", with: date))
    }
}
