//
//  SwipeGestureComponent.swift
//  Bridgekit
//
//  The native half of "swipe-gesture": keeps iOS 26's back swipe from
//  anywhere on the screen off a page whose rows open with a swipe to the
//  right (Bridgekit::Swipe with leading actions), the way Mail does. The web
//  half is bridgekit--swipe-gesture, which Bridgekit::Swipe adds to a row
//  with leading actions; contract in docs/components/swipe.md.
//
//  Web → native:
//    "connect"    {}  a row with leading actions is on the page
//    "disconnect" {}  it went
//
//  While any such row is on the page and the screen is showing, a pan
//  recognizer of bridgekit's on the screen's view takes rightward drags
//  first, and the navigation controller's
//  interactiveContentPopGestureRecognizer waits for it to fail, which it
//  doesn't: so a drag to the right is the row's. (UIKit manages that
//  recognizer's isEnabled itself, so it can't simply be turned off.) The pan
//  cancels no touches, so the page still gets every one, and the back swipe
//  from the screen's left edge still works. Before iOS 26 there is no such
//  gesture, and nothing changes.
//

import HotwireNative
import UIKit

public final class SwipeGestureComponent: BridgeComponent {
    override public nonisolated class var name: String { "swipe-gesture" }

    /// Rows with leading actions on the page: each connects on its own.
    private(set) var rows = 0
    private var visible = true

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            rows += 1
        case "disconnect":
            rows = max(0, rows - 1)
        default:
            logger.warning("Unknown swipe-gesture event: \(message.event)")
            return
        }
        update()
    }

    override public func onViewWillAppear() {
        visible = true
        update()
    }

    // The navigation controller is shared: the next screen gets its back
    // swipe back.
    override public func onViewWillDisappear() {
        visible = false
        update()
    }

    private func update() {
        guard #available(iOS 26.0, *), let viewController,
              let contentPop = viewController.navigationController?.interactiveContentPopGestureRecognizer else { return }
        let claim = claim ?? SwipeGesture.Claim()
        if self.claim == nil {
            viewController.view.addGestureRecognizer(claim)
            contentPop.require(toFail: claim)
            self.claim = claim
        }
        claim.isEnabled = visible && rows > 0
    }

    /// The pan that holds iOS 26's back swipe off, once made.
    private(set) var claim: SwipeGesture.Claim?
}

@MainActor
enum SwipeGesture {
    /// Recognizes a drag to the right, alongside everything else, and
    /// cancels no touches: it is only there for the back swipe to wait on.
    final class Claim: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            let velocity = velocity(in: view)
            return velocity.x > 0 && abs(velocity.x) > abs(velocity.y)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
