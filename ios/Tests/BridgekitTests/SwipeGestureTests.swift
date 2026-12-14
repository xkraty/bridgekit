import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct SwipeGestureTests {
    let screen = FakeScreen()
    let navigation: UINavigationController
    let bridge: FakeBridge
    let component: SwipeGestureComponent

    init() {
        navigation = UINavigationController(rootViewController: UIViewController())
        navigation.pushViewController(screen, animated: false)
        navigation.loadViewIfNeeded()
        bridge = FakeBridge(destination: screen)
        component = SwipeGestureComponent(destination: screen, delegate: bridge)
        screen.loadViewIfNeeded()
    }

    /// Whether iOS 26's back swipe from anywhere is free: no claim, or one
    /// that is off.
    private var contentPopEnabled: Bool {
        !(component.claim?.isEnabled ?? false)
    }

    @Test func aRowTurnsTheFullScreenBackSwipeOffUntilTheLastOneGoes() throws {
        guard #available(iOS 26.0, *) else { return }
        component.didReceive(message: message("swipe-gesture", "connect"))
        component.didReceive(message: message("swipe-gesture", "connect"))
        #expect(contentPopEnabled == false)

        component.didReceive(message: message("swipe-gesture", "disconnect"))
        #expect(contentPopEnabled == false)
        component.didReceive(message: message("swipe-gesture", "disconnect"))
        #expect(contentPopEnabled == true)
    }

    @Test func theClaimSitsOnTheScreenAndCancelsNoTouches() throws {
        guard #available(iOS 26.0, *) else { return }
        component.didReceive(message: message("swipe-gesture", "connect"))

        let claim = try #require(component.claim)
        #expect(claim.view === screen.view)
        #expect(claim.cancelsTouchesInView == false)
    }

    @Test func theNextScreenGetsItBack() throws {
        guard #available(iOS 26.0, *) else { return }
        component.didReceive(message: message("swipe-gesture", "connect"))
        component.viewWillDisappear()
        #expect(contentPopEnabled == true)

        component.viewWillAppear()
        #expect(contentPopEnabled == false)
    }
}
