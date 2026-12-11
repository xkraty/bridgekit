// The native half of "calendar-event": adds an event to the phone's calendar
// through the system's editor, prefilled from the page. The web half is
// bridgekit--calendar-event (rendered by Bridgekit::CalendarEvent); contract
// in docs/components/calendar-event.md.
//
// Web → native:
//   "add"  { title, start, end?, allDay?, location?, notes?, url? }
// Native → web, as the reply to "add":
//   { status: "saved" | "cancelled" | "denied" }
//
// iOS 17+ runs EKEventEditViewController out of process when the app has no
// calendar access, so nothing is asked: the person sees the editor and
// taps Add. Before iOS 17 the editor needs full access, asked here once
// (the app declares NSCalendarsUsageDescription); without it the reply is
// "denied".

import EventKit
import EventKitUI
import HotwireNative
import UIKit

public final class CalendarEventComponent: BridgeComponent {
    override public nonisolated class var name: String { "calendar-event" }

    private var session: CalendarEditor.Session?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "add":
            guard let request: CalendarEditor.Request = message.data(), request.dates != nil else {
                return answer(.cancelled, to: message)
            }
            add(request, for: message)
        default:
            logger.warning("Unknown calendar-event event: \(message.event)")
        }
    }

    private func add(_ request: CalendarEditor.Request, for message: Message) {
        Task {
            let store = EKEventStore()
            guard await CalendarEditor.canEdit() else { return answer(.denied, to: message) }
            guard let presenter = viewController.map(Confirm.topmost), Confirm.canPresent(from: presenter),
                  let event = CalendarEditor.event(for: request, in: store) else {
                return answer(.cancelled, to: message)
            }

            let editor = EKEventEditViewController()
            editor.eventStore = store
            editor.event = event
            let session = CalendarEditor.Session { [weak self] status in
                self?.answer(status, to: message)
                self?.session = nil
            }
            editor.editViewDelegate = session
            self.session = session
            presenter.present(editor, animated: true)
        }
    }

    private func answer(_ status: CalendarEditor.Status, to message: Message) {
        Task { _ = try? await self.reply(with: message.replacing(data: CalendarEditor.Reply(status: status))) }
    }
}

@MainActor
enum CalendarEditor {
    struct Request: Decodable, Equatable {
        let title: String
        let start: String
        var end: String?
        var allDay: Bool?
        var location: String?
        var notes: String?
        var url: String?

        /// Start and end, the end at least the start; nil when the start
        /// can't be read. An unreadable end is an hour after the start
        /// (the same day for an all-day event).
        var dates: (start: Date, end: Date)? {
            let allDay = allDay ?? false
            guard let start = CalendarEditor.date(start, allDay: allDay) else { return nil }
            let fallback = allDay ? start : start.addingTimeInterval(3600)
            let end = end.flatMap { CalendarEditor.date($0, allDay: allDay) } ?? fallback
            return (start, max(end, start))
        }
    }

    enum Status: String, Encodable {
        case saved, cancelled, denied
    }

    struct Reply: Encodable, Equatable {
        let status: Status
    }

    /// An ISO 8601 date-time ("2026-12-11T15:30:00+01:00", fractions
    /// allowed), or for an all-day event a date ("2026-12-11") at the start
    /// of that day in the phone's time zone.
    nonisolated static func date(_ string: String, allDay: Bool, calendar: Calendar = .current) -> Date? {
        if allDay {
            let parts = string.prefix(10).split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: string)
    }

    static func event(for request: Request, in store: EKEventStore) -> EKEvent? {
        guard let dates = request.dates else { return nil }
        let event = EKEvent(eventStore: store)
        event.title = request.title
        event.startDate = dates.start
        event.endDate = dates.end
        event.isAllDay = request.allDay ?? false
        event.location = request.location
        event.notes = request.notes
        event.url = request.url.flatMap(URL.init(string:))
        return event
    }

    /// Whether the editor can show: always on iOS 17+, where it runs out of
    /// process; before that only with access, asked once if never asked.
    static func canEdit(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) async -> Bool {
        if #available(iOS 17.0, *) { return true }
        switch EKEventStore.authorizationStatus(for: .event) {
        case .authorized:
            return true
        case .notDetermined:
            guard info["NSCalendarsUsageDescription"] != nil else {
                logger.fault("calendar-event: before iOS 17 the app needs NSCalendarsUsageDescription in its Info.plist")
                return false
            }
            return (try? await EKEventStore().requestAccess(to: .event)) ?? false
        default:
            return false
        }
    }

    @MainActor
    final class Session: NSObject, @preconcurrency EKEventEditViewDelegate {
        private let onFinish: (Status) -> Void

        init(onFinish: @escaping (Status) -> Void) {
            self.onFinish = onFinish
        }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            controller.dismiss(animated: true)
            onFinish(action == .saved ? .saved : .cancelled)
        }
    }
}
