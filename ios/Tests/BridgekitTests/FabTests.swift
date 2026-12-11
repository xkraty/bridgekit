import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct FabTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: FabComponent

    init() {
        bridge = FakeBridge(destination: screen)
        component = FabComponent(destination: screen, delegate: bridge)
        screen.loadViewIfNeeded()
    }

    private var buttons: [UIButton] { screen.view.subviews.compactMap { $0 as? UIButton } }

    @Test func connectAddsAnIconButtonLabelledWithTheTitle() throws {
        component.didReceive(message: message("fab", "connect", #"{"title":"New booking","iosIcon":"plus","extended":false}"#))

        let button = try #require(buttons.first)
        #expect(button.configuration?.image != nil)
        #expect(button.configuration?.title == nil)
        #expect(button.accessibilityLabel == "New booking")
    }

    @Test func anExtendedButtonShowsItsTitle() throws {
        component.didReceive(message: message("fab", "connect", #"{"title":"New booking","iosIcon":"plus","extended":true}"#))

        #expect(try #require(buttons.first).configuration?.title == "New booking")
    }

    @Test func theSameButtonTwiceIsANoOpAndAChangeRebuildsIt() throws {
        component.didReceive(message: message("fab", "connect", #"{"title":"New","iosIcon":"plus"}"#))
        let first = try #require(buttons.first)

        component.didReceive(message: message("fab", "connect", #"{"title":"New","iosIcon":"plus"}"#))
        #expect(buttons.count == 1)
        #expect(buttons.first === first)

        component.didReceive(message: message("fab", "connect", #"{"title":"Compose","iosIcon":"square.and.pencil"}"#))
        #expect(buttons.count == 1)
        #expect(buttons.first !== first)
    }

    @Test func disconnectRemovesIt() {
        component.didReceive(message: message("fab", "connect", #"{"title":"New","iosIcon":"plus"}"#))
        component.didReceive(message: message("fab", "disconnect"))

        #expect(buttons.isEmpty)
    }

    @Test func itHidesWhileTheKeyboardIsUp() async throws {
        component.didReceive(message: message("fab", "connect", #"{"title":"New","iosIcon":"plus"}"#))
        let button = try #require(buttons.first)

        NotificationCenter.default.post(name: UIResponder.keyboardWillShowNotification, object: nil)
        #expect(!button.isUserInteractionEnabled)
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        #expect(button.isUserInteractionEnabled)
    }

    @Test func aTapReplies() async throws {
        component.didReceive(message: message("fab", "connect", #"{"title":"New","iosIcon":"plus"}"#))

        try #require(buttons.first).sendActions(for: .primaryActionTriggered)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(bridge.replies.last?.event == "connect")
    }
}
