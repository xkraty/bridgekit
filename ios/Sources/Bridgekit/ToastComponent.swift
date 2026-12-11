//
//  ToastComponent.swift
//  Bridgekit
//
//  The native half of "toast": a short message, like a Rails flash. The web
//  half is bridgekit--toast (rendered by Bridgekit::Toast); contract in
//  docs/components/toast.md.
//
//  Web → native:
//    "show"  { message, style: "default" | "error", duration }  (seconds)
//  No reply.
//
//  UIKit has no toast, so this draws one: a capsule at the top of the
//  screen, under the navigation bar, in inverted colours (or red for an
//  error) with a symbol. It slides down and fades in (only fades under
//  Reduce Motion), and leaves after `duration` (1–10 s), on a tap, or on an
//  upward swipe. VoiceOver reads it out. A new toast replaces the one
//  showing.
//

import HotwireNative
import UIKit

public final class ToastComponent: BridgeComponent {
    override public nonisolated class var name: String { "toast" }

    private weak var current: ToastView?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "show":
            guard let request: Toast.Request = message.data(), let view = viewController?.viewIfLoaded else { return }
            current?.dismiss(animated: false)
            current = Toast.present(request, in: view)
        default:
            logger.warning("Unknown toast event: \(message.event)")
        }
    }
}

/// The UIKit pieces, apart from the component so they can be tested alone.
@MainActor
enum Toast {
    struct Request: Decodable, Equatable {
        enum Style: String, Decodable {
            case `default`, error
        }

        let message: String
        var style: Style = .default
        var duration: TimeInterval = 4

        init(message: String, style: Style = .default, duration: TimeInterval = 4) {
            self.message = message
            self.style = style
            self.duration = duration
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            message = try container.decode(String.self, forKey: .message)
            style = (try? container.decodeIfPresent(Style.self, forKey: .style)) ?? .default
            duration = Toast.clamp(try container.decodeIfPresent(TimeInterval.self, forKey: .duration) ?? 4)
        }

        private enum CodingKeys: String, CodingKey {
            case message, style, duration
        }
    }

    nonisolated static func clamp(_ duration: TimeInterval) -> TimeInterval {
        min(max(duration, 1), 10)
    }

    /// Adds the toast to `view` and shows it; it removes itself.
    @discardableResult
    static func present(_ request: Request, in view: UIView, animated: Bool = !UIAccessibility.isReduceMotionEnabled) -> ToastView {
        let toast = ToastView(request: request)
        view.addSubview(toast)
        NSLayoutConstraint.activate([
            toast.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            toast.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toast.leadingAnchor.constraint(greaterThanOrEqualTo: view.layoutMarginsGuide.leadingAnchor),
            toast.trailingAnchor.constraint(lessThanOrEqualTo: view.layoutMarginsGuide.trailingAnchor)
        ])
        toast.show(animated: animated)
        UIAccessibility.post(notification: .announcement, argument: request.message)
        return toast
    }
}

/// The capsule itself.
final class ToastView: UIView {
    let request: Toast.Request
    let label = UILabel()
    let icon = UIImageView()
    private var dismissal: Task<Void, Never>?

    init(request: Toast.Request) {
        self.request = request
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let error = request.style == .error
        backgroundColor = error ? .systemRed : .label
        let foreground: UIColor = error ? .white : .systemBackground
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.15
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 4)

        icon.image = UIImage(systemName: error ? "exclamationmark.circle.fill" : "checkmark.circle.fill",
                             withConfiguration: UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .medium))
        icon.tintColor = foreground
        icon.setContentHuggingPriority(.required, for: .horizontal)

        label.text = request.message
        label.textColor = foreground
        label.font = UIFont.preferredFont(forTextStyle: .subheadline).withWeight(.semibold)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 3

        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])

        isAccessibilityElement = true
        accessibilityLabel = request.message
        accessibilityTraits = .staticText
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(tapped))
        swipe.direction = .up
        addGestureRecognizer(swipe)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = min(bounds.height / 2, 22)
    }

    func show(animated: Bool) {
        if animated {
            alpha = 0
            transform = CGAffineTransform(translationX: 0, y: -16)
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0) {
                self.alpha = 1
                self.transform = .identity
            }
        }
        dismissal = Task { [weak self, duration = request.duration] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.dismiss(animated: true)
        }
    }

    func dismiss(animated: Bool) {
        dismissal?.cancel()
        // Off screen there's nothing to fade, and UIKit can hold an off-window
        // animation's completion back, which would leave the toast behind.
        guard animated, window != nil else {
            removeFromSuperview()
            return
        }
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        UIView.animate(withDuration: 0.25, animations: {
            self.alpha = 0
            if !reduceMotion { self.transform = CGAffineTransform(translationX: 0, y: -16) }
        }, completion: { _ in self.removeFromSuperview() })
    }

    @objc private func tapped() {
        dismiss(animated: true)
    }
}

private extension UIFont {
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        let descriptor = fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        return UIFont(descriptor: descriptor, size: 0)
    }
}
