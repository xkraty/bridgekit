//
//  ConfirmComponent.swift
//  Bridgekit
//
//  The native half of "confirm": every data-turbo-confirm on the page asks
//  with a native dialog. The web half is bridgekit/confirm.js, which takes
//  over Turbo's confirm hook; contract in docs/components/confirm.md.
//
//  Web → native:
//    "show"  { title, description?, confirm?, cancel?, destructive }
//  Native → web, as the reply to that "show" message:
//    { confirmed }  true for the confirm button, false for cancel
//
//  A destructive confirm is an action sheet on iPhone (the confirm button in
//  red, cancel apart at the bottom); anything else, and every confirm on
//  iPad or Mac, is an alert. Labels the page didn't set are the package's own "OK"
//  and "Cancel", in English: an app in another language sets its labels on
//  the page.
//
//  Every "show" gets an answer, so Turbo's promise doesn't hang: an
//  unreadable message, a second confirm while one is up, or a screen that
//  can't present is a no.
//

import HotwireNative
import UIKit

public final class ConfirmComponent: BridgeComponent {
    override public nonisolated class var name: String { "confirm" }

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "show":
            guard let request: Confirm.Request = message.data() else {
                answer(false, to: message)
                return
            }
            show(request, for: message)
        default:
            logger.warning("Unknown confirm event: \(message.event)")
        }
    }

    private func show(_ request: Confirm.Request, for message: Message) {
        guard let presenter = viewController.map(Confirm.topmost), Confirm.canPresent(from: presenter) else {
            answer(false, to: message)
            return
        }

        let alert = Confirm.controller(for: request, idiom: presenter.traitCollection.userInterfaceIdiom) { [weak self] confirmed in
            self?.answer(confirmed, to: message)
        }
        presenter.present(alert, animated: true)
    }

    /// Replies to this very message, not the latest "show": the answer goes
    /// to the promise the page is waiting on.
    private func answer(_ confirmed: Bool, to message: Message) {
        reply(with: message.replacing(data: Confirm.Answer(confirmed: confirmed)))
    }
}

/// The UIKit pieces, apart from the component so they can be tested alone.
@MainActor
enum Confirm {
    struct Request: Decodable, Equatable {
        let title: String
        var description: String?
        var confirm: String?
        var cancel: String?
        var destructive = false

        private enum CodingKeys: String, CodingKey {
            case title, description, confirm, cancel, destructive
        }

        init(title: String, description: String? = nil, confirm: String? = nil, cancel: String? = nil, destructive: Bool = false) {
            self.title = title
            self.description = description
            self.confirm = confirm
            self.cancel = cancel
            self.destructive = destructive
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            description = try container.decodeIfPresent(String.self, forKey: .description)
            confirm = try container.decodeIfPresent(String.self, forKey: .confirm)
            cancel = try container.decodeIfPresent(String.self, forKey: .cancel)
            destructive = try container.decodeIfPresent(Bool.self, forKey: .destructive) ?? false
        }
    }

    struct Answer: Encodable {
        let confirmed: Bool
    }

    /// An action sheet only on iPhone: on iPad (and Mac Catalyst) it would
    /// need a popover anchor the page can't give.
    static func style(for request: Request, idiom: UIUserInterfaceIdiom) -> UIAlertController.Style {
        request.destructive && idiom == .phone ? .actionSheet : .alert
    }

    /// UIKit drops a presentation silently from a view off screen, or from
    /// one already presenting (say, a modal on its way out); the page would
    /// wait forever. Those, and another dialog up, answer no instead.
    static func canPresent(from presenter: UIViewController) -> Bool {
        presenter.viewIfLoaded?.window != nil
            && presenter.presentedViewController == nil
            && !(presenter is UIAlertController)
    }

    static func controller(for request: Request, idiom: UIUserInterfaceIdiom,
                           onAnswer: @escaping (Bool) -> Void) -> UIAlertController {
        let alert = UIAlertController(title: request.title, message: request.description,
                                      preferredStyle: style(for: request, idiom: idiom))
        let confirm = UIAlertAction(title: request.confirm ?? Strings.ok,
                                    style: request.destructive ? .destructive : .default) { _ in onAnswer(true) }
        alert.addAction(confirm)
        alert.addAction(UIAlertAction(title: request.cancel ?? Strings.cancel, style: .cancel) { _ in onAnswer(false) })
        alert.preferredAction = request.destructive ? nil : confirm
        return alert
    }

    /// What is on screen above the web view: a page in a modal presents
    /// over that modal.
    static func topmost(from viewController: UIViewController) -> UIViewController {
        var top = viewController
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

/// The package's own labels, for confirms that didn't name theirs.
enum Strings {
    static let bundle = Bundle.module

    static var ok: String { String(localized: "confirm.ok", defaultValue: "OK", bundle: bundle) }
    static var cancel: String { String(localized: "confirm.cancel", defaultValue: "Cancel", bundle: bundle) }
    static var share: String { String(localized: "share.button", defaultValue: "Share", bundle: bundle) }
    static var clear: String { String(localized: "date-picker.clear", defaultValue: "Clear", bundle: bundle) }
}
