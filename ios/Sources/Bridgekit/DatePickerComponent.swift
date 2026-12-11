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
//    "pick"  { mode: "date" | "time" | "datetime", value?, min?, max?, minuteInterval, title?, clearable }
//  Native → web, the reply:
//    { status: "picked" | "cleared" | "cancelled", value? }
//
//  Values are the input's own strings ("2026-12-11", "09:15",
//  "2026-12-11T09:15"), read and written in the phone's time zone, as the
//  web's date inputs have no zone. The calendar is inline for dates, wheels
//  for times.
//

import HotwireNative
import UIKit

public final class DatePickerComponent: BridgeComponent {
    override public nonisolated class var name: String { "date-picker" }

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
            presenter.present(sheet.wrapped(), animated: true)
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

            title = request.title
            navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
                self?.close(Reply(status: "cancelled"))
            })
            var right = [UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
                guard let self else { return }
                close(Reply(status: "picked", value: DatePick.string(from: picker.date, mode: request.mode)))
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
            picker.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(picker)
            NSLayoutConstraint.activate([
                picker.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                picker.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 8),
                picker.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8)
            ])
        }

        /// In a navigation controller for its bar, as a sheet as tall as the picker.
        func wrapped() -> UINavigationController {
            let navigation = UINavigationController(rootViewController: self)
            navigation.navigationBar.prefersLargeTitles = false
            navigationItem.largeTitleDisplayMode = .never
            if let sheet = navigation.sheetPresentationController {
                if #available(iOS 16.0, *) {
                    let height = picker.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height + 24
                    sheet.detents = [.custom { _ in height }, .large()]
                } else {
                    sheet.detents = [.medium(), .large()]
                }
                sheet.prefersGrabberVisible = true
            }
            navigation.presentationController?.delegate = self
            return navigation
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
