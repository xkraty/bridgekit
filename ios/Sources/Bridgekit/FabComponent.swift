//
//  FabComponent.swift
//  Bridgekit
//
//  The native half of "fab": the page's primary action as a floating
//  button. The web half is bridgekit--fab (rendered by Bridgekit::Fab);
//  contract in docs/components/fab.md.
//
//  Web → native:
//    "connect"    { title, iosIcon?, extended }
//    "disconnect" remove the button
//  Native → web, as the reply to "connect":
//    {}           tapped; the web clicks its link or button
//
//  A UIButton on the screen's view, 16 pt from the trailing edge and the
//  bottom of the safe area, which is above the tab bar. A 56 pt circle with
//  the icon (the title as its VoiceOver label), or a capsule with icon and
//  title when extended. Liquid Glass (.prominentGlass) on iOS 26, a filled
//  button with a shadow before, in the app's tint colour. It hides while the
//  keyboard is up. Showing the same button twice is a no-op.
//

import HotwireNative
import UIKit

public final class FabComponent: BridgeComponent {
    override public nonisolated class var name: String { "fab" }

    private var shown: Fab.Request?
    private weak var button: UIButton?
    private var keyboard: Fab.KeyboardWatcher?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: Fab.Request = message.data() else { return }
            show(request)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown fab event: \(message.event)")
        }
    }

    private func show(_ request: Fab.Request) {
        guard let view = viewController?.view else { return }
        if request == shown, let button, button.superview === view { return }
        remove()

        let button = Fab.button(for: request) { [weak self] in
            self?.reply(to: "connect")
        }
        Fab.place(button, in: view)
        self.button = button
        keyboard = Fab.KeyboardWatcher(button: button)
        shown = request
    }

    private func remove() {
        keyboard = nil
        button?.removeFromSuperview()
        button = nil
        shown = nil
    }
}

/// The UIKit pieces, apart from the component so they can be tested alone.
@MainActor
enum Fab {
    struct Request: Decodable, Equatable {
        let title: String
        var iosIcon: String?
        var extended = false
        var color: String?

        init(title: String, iosIcon: String? = nil, extended: Bool = false, color: String? = nil) {
            self.title = title
            self.iosIcon = iosIcon
            self.extended = extended
            self.color = color
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            iosIcon = try container.decodeIfPresent(String.self, forKey: .iosIcon)
            extended = try container.decodeIfPresent(Bool.self, forKey: .extended) ?? false
            color = try? container.decodeIfPresent(String.self, forKey: .color)
        }

        private enum CodingKeys: String, CodingKey {
            case title, iosIcon, extended, color
        }
    }

    static let size: CGFloat = 56
    static let margin: CGFloat = 16

    static func button(for request: Request, onTap: @escaping () -> Void) -> UIButton {
        var configuration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            configuration = .prominentGlass()
        } else {
            configuration = .filled()
        }
        configuration.cornerStyle = .capsule
        configuration.image = Bridgekit.icon(named: request.iosIcon)?
            .applyingSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold))
        let showsTitle = request.extended || configuration.image == nil
        if showsTitle {
            configuration.title = request.title
            configuration.imagePadding = 8
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 22)
            configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var attributes = attributes
                attributes.font = UIFont.preferredFont(forTextStyle: .headline)
                return attributes
            }
        }

        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in onTap() })
        // A filled (and a prominent glass) button takes its fill from the tint.
        button.tintColor = Bridgekit.tint(request.color)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityLabel = request.title
        button.heightAnchor.constraint(equalToConstant: size).isActive = true
        if showsTitle {
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: size).isActive = true
        } else {
            button.widthAnchor.constraint(equalToConstant: size).isActive = true
        }
        if #unavailable(iOS 26.0) {
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOpacity = 0.2
            button.layer.shadowRadius = 8
            button.layer.shadowOffset = CGSize(width: 0, height: 4)
        }
        return button
    }

    static func place(_ button: UIButton, in view: UIView) {
        view.addSubview(button)
        NSLayoutConstraint.activate([
            button.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -margin),
            button.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -margin)
        ])
    }

    /// Hides the button while the keyboard is up. Selector observers, so
    /// NotificationCenter lets go of it when it goes, with or without a
    /// disconnect.
    @MainActor
    final class KeyboardWatcher: NSObject {
        private weak var button: UIButton?

        init(button: UIButton) {
            self.button = button
            super.init()
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
            center.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
        }

        @objc private func keyboardWillShow() {
            Fab.setHidden(true, button)
        }

        @objc private func keyboardWillHide() {
            Fab.setHidden(false, button)
        }
    }

    static func setHidden(_ hidden: Bool, _ button: UIButton?) {
        guard let button else { return }
        UIView.animate(withDuration: 0.2) {
            button.alpha = hidden ? 0 : 1
        }
        button.isUserInteractionEnabled = !hidden
    }
}
