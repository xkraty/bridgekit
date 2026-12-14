//
//  SectionIndexComponent.swift
//  Bridgekit
//
//  The native half of "section-index": the strip of letters down the side
//  of a long list, like iOS Contacts'. The web half is
//  bridgekit--section-index (rendered by Bridgekit::SectionIndex); contract
//  in docs/components/section-index.md.
//
//  Web → native:
//    "connect"    { label, haptic?, entries: [{ title, label?, live }] }
//    "disconnect" remove the strip
//  Native → web, as the reply to "connect", once per jump:
//    { index }    the entry to jump to; the web scrolls its section to the top
//
//  A narrow strip on the trailing edge of the screen, centred between the
//  navigation bar and the tab bar, drawn like UITableView's index: live
//  letters in the tint colour, empty ones dimmed. A touch jumps to the letter
//  under it and a drag scrubs, each new letter playing the haptic (a
//  selection tick by default). Scrubbing over an empty letter lands on the
//  nearest live one. VoiceOver reads it as one adjustable element: swipe up
//  or down to move between the live letters.
//

import HotwireNative
import UIKit

public final class SectionIndexComponent: BridgeComponent {
    override public nonisolated class var name: String { "section-index" }

    private weak var strip: SectionIndex.Strip?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: SectionIndex.Request = message.data() else { return }
            show(request)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown section-index event: \(message.event)")
        }
    }

    private func show(_ request: SectionIndex.Request) {
        guard let view = viewController?.view else { return }
        guard request.entries.contains(where: \.live) else { return remove() }

        // An update (a morph, a filtered list) keeps the strip, so a finger
        // on it isn't interrupted.
        if let strip, strip.superview === view {
            strip.request = request
            return
        }

        let strip = SectionIndex.Strip(request: request)
        strip.onJump = { [weak self] index in
            self?.reply(to: "connect", with: SectionIndex.Jump(index: index))
        }
        SectionIndex.place(strip, in: view)
        self.strip = strip
    }

    private func remove() {
        strip?.removeFromSuperview()
        strip = nil
    }
}

/// The UIKit pieces, apart from the component so they can be tested alone.
@MainActor
enum SectionIndex {
    struct Entry: Decodable, Equatable {
        let title: String
        var label: String?
        var live = false

        init(title: String, label: String? = nil, live: Bool) {
            self.title = title
            self.label = label
            self.live = live
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            label = try container.decodeIfPresent(String.self, forKey: .label)
            live = try container.decodeIfPresent(Bool.self, forKey: .live) ?? false
        }

        private enum CodingKeys: String, CodingKey {
            case title, label, live
        }

        /// What VoiceOver reads: the label ("Other" for "#"), else the title.
        var spoken: String { label ?? title }
    }

    struct Request: Decodable, Equatable {
        var label: String?
        var haptic: String?
        let entries: [Entry]
    }

    struct Jump: Encodable {
        let index: Int
    }

    static let width: CGFloat = 20
    static let rowHeight: CGFloat = 15
    static let margin: CGFloat = 8

    /// The entry under a finger at `y`, for `count` rows spread evenly over
    /// `height`; clamped, so dragging past either end keeps the first or the
    /// last. nil when there are no rows.
    nonisolated static func entry(at y: CGFloat, height: CGFloat, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard height > 0 else { return 0 }
        return min(count - 1, max(0, Int((y / height) * CGFloat(count))))
    }

    /// The live entry nearest `index`: itself, else the closest before it,
    /// else the closest after. nil when none is live.
    nonisolated static func nearestLive(_ index: Int, _ live: [Bool]) -> Int? {
        guard !live.isEmpty else { return nil }
        let start = min(max(index, 0), live.count - 1)
        if let before = (0...start).reversed().first(where: { live[$0] }) { return before }
        return live.indices.first { $0 > start && live[$0] }
    }

    static func place(_ strip: Strip, in view: UIView) {
        view.addSubview(strip)
        let guide = view.safeAreaLayoutGuide
        let height = strip.heightAnchor.constraint(equalToConstant: strip.preferredHeight)
        height.priority = .defaultHigh
        strip.height = height
        NSLayoutConstraint.activate([
            strip.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -2),
            strip.centerYAnchor.constraint(equalTo: guide.centerYAnchor),
            strip.topAnchor.constraint(greaterThanOrEqualTo: guide.topAnchor, constant: margin),
            strip.bottomAnchor.constraint(lessThanOrEqualTo: guide.bottomAnchor, constant: -margin),
            strip.widthAnchor.constraint(equalToConstant: width),
            height
        ])
    }

    /// The strip: one label per entry, and the touch tracking that scrubs.
    final class Strip: UIControl {
        var request: Request {
            didSet {
                guard request != oldValue else { return }
                rebuild()
            }
        }

        /// A jump to the entry at an index: the web scrolls to its section.
        var onJump: ((Int) -> Void)?

        fileprivate var height: NSLayoutConstraint?
        private let stack = UIStackView()
        private var current: Int?
        private var selection: UISelectionFeedbackGenerator?

        init(request: Request) {
            self.request = request
            super.init(frame: .zero)
            translatesAutoresizingMaskIntoConstraints = false
            layer.cornerRadius = SectionIndex.width / 2
            layer.cornerCurve = .continuous

            stack.axis = .vertical
            stack.distribution = .fillEqually
            stack.isUserInteractionEnabled = false
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
                stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
                stack.leadingAnchor.constraint(equalTo: leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])

            isAccessibilityElement = true
            accessibilityTraits = .adjustable
            rebuild()
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        var preferredHeight: CGFloat {
            CGFloat(request.entries.count) * SectionIndex.rowHeight + 8
        }

        /// The labels, for tests.
        var labels: [UILabel] { stack.arrangedSubviews.compactMap { $0 as? UILabel } }

        override func tintColorDidChange() {
            super.tintColorDidChange()
            colorLabels()
        }

        // A wider target than the letters: a thumb reaches for the edge.
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            bounds.inset(by: UIEdgeInsets(top: -4, left: -16, bottom: -4, right: -4)).contains(point)
        }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            current = nil
            if haptic == .selection {
                selection = UISelectionFeedbackGenerator()
                selection?.prepare()
            }
            setScrubbing(true)
            scrub(to: touch.location(in: stack).y)
            return true
        }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            scrub(to: touch.location(in: stack).y)
            return true
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            setScrubbing(false)
            selection = nil
        }

        override func cancelTracking(with event: UIEvent?) {
            setScrubbing(false)
            selection = nil
        }

        override func accessibilityIncrement() {
            step(by: 1)
        }

        override func accessibilityDecrement() {
            step(by: -1)
        }

        /// Jumps to the live entry under `y` (in the stack's coordinates),
        /// if it isn't the one already shown.
        func scrub(to y: CGFloat) {
            let entries = request.entries
            guard let under = SectionIndex.entry(at: y, height: stack.bounds.height, count: entries.count),
                  let index = SectionIndex.nearestLive(under, entries.map(\.live)),
                  index != current else { return }
            jump(to: index)
        }

        private func jump(to index: Int) {
            current = index
            accessibilityValue = request.entries[index].spoken
            if let selection {
                selection.selectionChanged()
                selection.prepare()
            } else if let haptic {
                Haptic.play(haptic)
            }
            onJump?(index)
        }

        // VoiceOver: the next or previous live entry.
        private func step(by offset: Int) {
            let live = request.entries.indices.filter { request.entries[$0].live }
            guard !live.isEmpty else { return }
            let position = current.flatMap { live.firstIndex(of: $0) }
            let next = position.map { min(max($0 + offset, 0), live.count - 1) } ?? (offset > 0 ? 0 : live.count - 1)
            guard live[next] != current else { return }
            jump(to: live[next])
        }

        private var haptic: Haptic.Kind? {
            request.haptic.flatMap(Haptic.Kind.init(rawValue:))
        }

        private func setScrubbing(_ scrubbing: Bool) {
            UIView.animate(withDuration: 0.15) {
                self.backgroundColor = scrubbing ? .tertiarySystemFill : .clear
            }
        }

        private func rebuild() {
            stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for entry in request.entries {
                let label = UILabel()
                label.text = entry.title
                label.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
                label.adjustsFontForContentSizeCategory = false
                label.adjustsFontSizeToFitWidth = true
                label.minimumScaleFactor = 0.5
                label.textAlignment = .center
                stack.addArrangedSubview(label)
            }
            colorLabels()
            height?.constant = preferredHeight
            accessibilityLabel = request.label
            if let current, !request.entries.indices.contains(current) { self.current = nil }
            accessibilityValue = current.map { request.entries[$0].spoken }
                ?? request.entries.first(where: \.live)?.spoken
        }

        private func colorLabels() {
            for (label, entry) in zip(labels, request.entries) {
                label.textColor = entry.live ? tintColor : .tertiaryLabel
            }
        }
    }
}
