//
//  DatePickerComponent.swift
//  Bridgekit
//
//  The native half of "date-picker": a date, time or date-and-time field
//  opens UIDatePicker in a sheet, with a minute step and the field's min
//  and max. The web half is bridgekit--date-picker (put on an <input> by
//  Bridgekit::DatePicker.data); contract in docs/components/date-picker.md.
//
//  Web → native:
//    "pick"  { mode: "date" | "time" | "datetime", value?, min?, max?, minuteInterval, title?, clearable,
//            locale?, immediate?, today?, marks? }
//    "marks" { days: { "2026-12-30": 0.6 } }  how full the days of a month asked for are
//  Native → web, the reply:
//    { status: "picked" | "cleared" | "cancelled", value? }
//    { status: "month", value: "2026-12" }  with `marks`, each month shown, before the answer
//
//  Values are the input's own strings ("2026-12-11", "09:15",
//  "2026-12-11T09:15"), read and written in the phone's time zone, as the
//  web's date inputs have no zone. The calendar is inline for dates, wheels
//  for times. With `immediate`, a date is a UICalendarView instead: the day
//  tapped is the answer. (A UIDatePicker also changes its date when only its
//  month does, so it can't tell a tap.)
//

import HotwireNative
import UIKit

public final class DatePickerComponent: BridgeComponent {
    override public nonisolated class var name: String { "date-picker" }

    private weak var sheet: DatePick.Sheet?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "pick":
            guard let request: DatePick.Request = message.data(),
                  let presenter = viewController.map(Confirm.topmost),
                  !(presenter is DatePick.Sheet) else { return }
            let sheet = DatePick.Sheet(request: request) { [weak self] reply in
                self?.reply(with: message.replacing(data: reply))
            }
            self.sheet = sheet
            presenter.present(sheet.wrapped(), animated: true)
        case "marks":
            guard let marks: DatePick.Marks = message.data() else { return }
            sheet?.mark(marks.days)
        default:
            logger.warning("Unknown date-picker event: \(message.event)")
        }
    }
}

@MainActor
enum DatePick {
    struct Request: Decodable {
        let mode: String
        var value: String?
        var min: String?
        var max: String?
        var minuteInterval: Int?
        var title: String?
        var clearable: Bool?
        /// The page's language, "it"; the phone's when missing.
        var locale: String?
        var immediate: Bool?
        var today: String?
        var marks: Bool?
    }

    /// How full days are, 0 to 1.
    struct Marks: Decodable {
        let days: [String: Double]
    }

    struct Reply: Encodable, Equatable {
        let status: String
        var value: String?
    }

    nonisolated static func pickerMode(for mode: String) -> UIDatePicker.Mode {
        switch mode {
        case "time": .time
        case "datetime": .dateAndTime
        default: .date
        }
    }

    /// The input's formats for a mode; the first is the one written.
    nonisolated static func formats(for mode: String) -> [String] {
        switch mode {
        case "time": ["HH:mm", "HH:mm:ss", "HH:mm:ss.SSS"]
        case "datetime": ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSS"]
        default: ["yyyy-MM-dd"]
        }
    }

    nonisolated static func formatter(_ format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }

    /// The input's string as a date, nil for none or one it can't read. A
    /// time alone is that time today.
    nonisolated static func date(from string: String?, mode: String, timeZone: TimeZone = .current, today: Date = Date()) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        for format in formats(for: mode) {
            guard let date = formatter(format, timeZone: timeZone).date(from: string) else { continue }
            guard mode == "time" else { return date }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let time = calendar.dateComponents([.hour, .minute, .second], from: date)
            return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: today)
        }
        return nil
    }

    nonisolated static func string(from date: Date, mode: String, timeZone: TimeZone = .current) -> String {
        formatter(formats(for: mode)[0], timeZone: timeZone).string(from: date)
    }

    /// The page's language with the phone's region ("it" on a US phone is
    /// it_US), so the names are the page's and the week starts as set.
    nonisolated static func locale(_ language: String?, current: Locale = .current) -> Locale {
        guard let language, !language.isEmpty else { return current }
        let identifier = language.replacingOccurrences(of: "-", with: "_")
        guard !identifier.contains("_"), let region = current.regionCode else { return Locale(identifier: identifier) }
        return Locale(identifier: "\(identifier)_\(region)")
    }

    /// The Gregorian calendar, its week starting as the phone's does.
    nonisolated static func calendar(locale: Locale) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    /// Whether today is between min and max.
    nonisolated static func allowed(_ date: Date, min: Date?, max: Date?) -> Bool {
        let day = Calendar.current.startOfDay(for: date)
        if let min, day < Calendar.current.startOfDay(for: min) { return false }
        if let max, day > Calendar.current.startOfDay(for: max) { return false }
        return true
    }

    /// A step UIDatePicker takes: it must divide an hour.
    nonisolated static func minuteInterval(_ minutes: Int?) -> Int {
        guard let minutes, minutes > 0, minutes <= 30, 60 % minutes == 0 else { return 1 }
        return minutes
    }

    /// The picker, with Cancel, Done and (for a field that may be empty) Clear.
    final class Sheet: UIViewController, UIAdaptivePresentationControllerDelegate {
        let request: Request
        let picker = UIDatePicker()
        private var onFinish: ((Reply) -> Void)?
        private(set) var marks: [String: Double] = [:]
        private var askedMonths: Set<String> = []
        /// What the sheet shows: the picker, or the calendar with `immediate`.
        private lazy var content: UIView = immediateCalendar() ?? picker

        init(request: Request, onFinish: @escaping (Reply) -> Void) {
            self.request = request
            self.onFinish = onFinish
            super.init(nibName: nil, bundle: nil)
            configure()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        private func configure() {
            let mode = request.mode
            picker.datePickerMode = DatePick.pickerMode(for: mode)
            picker.preferredDatePickerStyle = mode == "time" ? .wheels : .inline
            picker.minuteInterval = DatePick.minuteInterval(request.minuteInterval)
            picker.minimumDate = DatePick.date(from: request.min, mode: mode)
            picker.maximumDate = DatePick.date(from: request.max, mode: mode)
            if let value = DatePick.date(from: request.value, mode: mode) { picker.date = value }
            let locale = DatePick.locale(request.locale)
            picker.locale = locale
            if mode != "time" { picker.calendar = DatePick.calendar(locale: locale) }

            title = request.title
            navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
                self?.close(Reply(status: "cancelled"))
            })
            if isImmediate {
                if let today = request.today, DatePick.allowed(Date(), min: picker.minimumDate, max: picker.maximumDate) {
                    navigationItem.rightBarButtonItem = UIBarButtonItem(title: today, primaryAction: UIAction { [weak self] _ in
                        self?.pick(Date())
                    })
                }
                return
            }
            var right = [UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
                guard let self else { return }
                pick(picker.date)
            })]
            if request.clearable == true {
                right.append(UIBarButtonItem(title: Strings.clear, primaryAction: UIAction { [weak self] _ in
                    self?.close(Reply(status: "cleared"))
                }))
            }
            navigationItem.rightBarButtonItems = right
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .systemBackground
            content.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(content)
            NSLayoutConstraint.activate([
                content.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                content.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 8),
                content.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8)
            ])
        }

        /// In a navigation controller for its bar, as a sheet as tall as the picker.
        func wrapped() -> UINavigationController {
            let navigation = UINavigationController(rootViewController: self)
            navigation.navigationBar.prefersLargeTitles = false
            navigationItem.largeTitleDisplayMode = .never
            if let sheet = navigation.sheetPresentationController {
                if #available(iOS 16.0, *) {
                    sheet.detents = [.custom { [weak self, weak navigation] context in
                        guard let self, let navigation else { return nil }
                        return min(height(in: navigation), context.maximumDetentValue)
                    }, .large()]
                } else {
                    sheet.detents = [.medium(), .large()]
                }
                sheet.prefersGrabberVisible = true
            }
            navigation.presentationController?.delegate = self
            return navigation
        }

        /// The bar above the content, the content at the width it is shown at
        /// (the calendar's rows grow with it) and some air under it. The
        /// detent adds the bottom safe area itself.
        func height(in navigation: UINavigationController) -> CGFloat {
            let width = (navigation.viewIfLoaded?.bounds.width ?? UIScreen.main.bounds.width) - 16
            let fitted = content.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
            )
            let bar = max(navigation.navigationBar.frame.maxY, navigation.navigationBar.intrinsicContentSize.height + 16)
            return bar + fitted.height + 16
        }

        private var isImmediate: Bool {
            if #available(iOS 16.0, *) { return request.immediate == true && request.mode == "date" }
            return false
        }

        private func immediateCalendar() -> UIView? {
            guard isImmediate, #available(iOS 16.0, *) else { return nil }
            let calendarView = UICalendarView()
            calendarView.calendar = picker.calendar
            calendarView.locale = DatePick.locale(request.locale)
            calendarView.availableDateRange = DateInterval(start: picker.minimumDate ?? .distantPast, end: picker.maximumDate ?? .distantFuture)
            let selection = UICalendarSelectionSingleDate(delegate: self)
            let shown = picker.calendar.dateComponents([.year, .month, .day], from: picker.date)
            if request.value != nil { selection.selectedDate = shown }
            calendarView.selectionBehavior = selection
            calendarView.visibleDateComponents = shown
            if request.marks == true { calendarView.delegate = self }
            return calendarView
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard #available(iOS 16.0, *), let calendar = content as? UICalendarView else { return }
            askForMarks(of: calendar.visibleDateComponents)
        }

        /// Each month once, as it comes on screen.
        func askForMarks(of month: DateComponents) {
            guard request.marks == true, let onFinish, let year = month.year, let number = month.month else { return }
            let name = String(format: "%04d-%02d", year, number)
            guard askedMonths.insert(name).inserted else { return }
            onFinish(Reply(status: "month", value: name))
        }

        func mark(_ days: [String: Double]) {
            marks.merge(days) { $1 }
            guard #available(iOS 16.0, *), let calendar = content as? UICalendarView else { return }
            let changed = days.keys.compactMap { DatePick.date(from: $0, mode: "date") }
                .map { picker.calendar.dateComponents([.year, .month, .day], from: $0) }
            calendar.reloadDecorations(forDateComponents: changed, animated: true)
        }

        fileprivate func pick(_ date: Date) {
            close(Reply(status: "picked", value: DatePick.string(from: date, mode: request.mode)))
        }

        private func close(_ reply: Reply) {
            finish(reply)
            dismiss(animated: true)
        }

        private func finish(_ reply: Reply) {
            guard let onFinish else { return }
            self.onFinish = nil
            onFinish(reply)
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            finish(Reply(status: "cancelled"))
        }
    }
}

@available(iOS 16.0, *)
extension DatePick.Sheet: UICalendarSelectionSingleDateDelegate {
    func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
        // Nil: the day already chosen, tapped again.
        guard let date = dateComponents.flatMap(picker.calendar.date(from:)) else { return pick(picker.date) }
        pick(date)
    }
}

@available(iOS 16.0, *)
extension DatePick.Sheet: UICalendarViewDelegate {
    func calendarView(_ calendarView: UICalendarView, decorationFor dateComponents: DateComponents) -> UICalendarView.Decoration? {
        guard let date = picker.calendar.date(from: dateComponents),
              let fill = marks[DatePick.string(from: date, mode: "date")] else { return nil }
        return .customView { DatePick.FillLine(fill: fill) }
    }

    func calendarView(_ calendarView: UICalendarView, didChangeVisibleDateComponentsFrom previousDateComponents: DateComponents) {
        askForMarks(of: calendarView.visibleDateComponents)
    }
}

extension DatePick {
    /// A short line under a day, as full as the day is.
    final class FillLine: UIView {
        private let fill: CGFloat
        private let bar = UIView()

        init(fill: Double) {
            self.fill = CGFloat(min(1, max(0, fill)))
            super.init(frame: CGRect(origin: .zero, size: Self.size))
            backgroundColor = .tertiarySystemFill
            layer.cornerRadius = Self.size.height / 2
            clipsToBounds = true
            addSubview(bar)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        private static let size = CGSize(width: 20, height: 3)

        override var intrinsicContentSize: CGSize { Self.size }

        override func layoutSubviews() {
            super.layoutSubviews()
            bar.backgroundColor = tintColor
            let width = bounds.width * fill
            let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
            bar.frame = CGRect(x: isRightToLeft ? bounds.width - width : 0, y: 0, width: width, height: bounds.height)
        }
    }
}
