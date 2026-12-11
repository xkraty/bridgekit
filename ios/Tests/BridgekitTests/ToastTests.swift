import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct ToastTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: ToastComponent

    init() {
        bridge = FakeBridge(destination: screen)
        component = ToastComponent(destination: screen, delegate: bridge)
        screen.loadViewIfNeeded()
    }

    private var toasts: [ToastView] { screen.view.subviews.compactMap { $0 as? ToastView } }

    @Test func decodesTheShowMessage() throws {
        let request = try #require(message("toast", "show", #"{"message":"Booking saved","style":"error","duration":6}"#).data() as Toast.Request?)

        #expect(request == Toast.Request(message: "Booking saved", style: .error, duration: 6))
    }

    @Test func styleAndDurationAreOptionalAndTheDurationIsClamped() throws {
        let plain = try #require(message("toast", "show", #"{"message":"Saved"}"#).data() as Toast.Request?)
        let long = try #require(message("toast", "show", #"{"message":"Saved","style":"loud","duration":60}"#).data() as Toast.Request?)

        #expect(plain == Toast.Request(message: "Saved"))
        #expect(long.style == .default)
        #expect(long.duration == 10)
    }

    @Test func showAddsTheToastToTheScreen() throws {
        component.didReceive(message: message("toast", "show", #"{"message":"Booking saved"}"#))

        let toast = try #require(toasts.first)
        #expect(toast.label.text == "Booking saved")
        #expect(toast.accessibilityLabel == "Booking saved")
        #expect(toast.backgroundColor == .label)
    }

    @Test func anErrorToastIsRed() throws {
        component.didReceive(message: message("toast", "show", #"{"message":"Couldn't save","style":"error"}"#))

        #expect(try #require(toasts.first).backgroundColor == .systemRed)
    }

    @Test func aNewToastReplacesTheOneShowing() throws {
        component.didReceive(message: message("toast", "show", #"{"message":"One"}"#))
        component.didReceive(message: message("toast", "show", #"{"message":"Two"}"#))

        #expect(toasts.map(\.label.text) == ["Two"])
    }

    @Test func itLeavesAfterItsDuration() async throws {
        let toast = Toast.present(Toast.Request(message: "Saved", duration: 1), in: screen.view, animated: false)
        #expect(toast.superview === screen.view)

        try await Task.sleep(nanoseconds: 2_500_000_000)

        #expect(toast.superview == nil)
    }
}
