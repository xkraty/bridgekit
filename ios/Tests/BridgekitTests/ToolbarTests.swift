import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct ToolbarTests {
    let screen = FakeScreen()
    let navigation: UINavigationController
    let bridge: FakeBridge
    let component: ToolbarComponent

    static let toolbar = """
    {"more":"Más","items":[
      {"title":"Call","iosIcon":"phone","placement":"bar","enabled":true},
      {"title":"Move","iosIcon":"calendar","placement":"primary","enabled":true},
      {"title":"Cancel","placement":"more","enabled":true,"destructive":true},
      {"title":"Note","iosIcon":"pencil","placement":"bar","enabled":false}
    ]}
    """

    init() {
        navigation = UINavigationController(rootViewController: screen)
        bridge = FakeBridge(destination: screen)
        component = ToolbarComponent(destination: screen, delegate: bridge)
    }

    @Test func connectLaysOutTheGroupTheMenuAndThePrimaryApart() throws {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))

        let items = try #require(screen.toolbarItems)
        #expect(items.count == 5)
        #expect(items[0].accessibilityLabel == "Call")
        #expect(items[1].accessibilityLabel == "Note")
        #expect(items[2].accessibilityLabel == "Más")
        #expect(items[2].menu?.children.map(\.title) == ["Cancel"])
        #expect(items[4].accessibilityLabel == "Move")
        #expect(!navigation.isToolbarHidden)
    }

    @Test func buttonsShowTheirIconWithTheTitleAsTheLabel() throws {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))
        let call = try #require(screen.toolbarItems?.first)

        #expect(call.image != nil)
        #expect(call.title == nil)
    }

    @Test func aDisabledItemIsDisabledAndADestructiveOneIsRed() throws {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))
        let items = try #require(screen.toolbarItems)
        let cancel = try #require(items[2].menu?.children.first as? UIAction)

        #expect(items[1].isEnabled == false)
        #expect(cancel.attributes.contains(.destructive))
    }

    static let labelled = Self.toolbar.replacingOccurrences(of: #""placement":"primary","#, with: #""placement":"primary","label":true,"#)

    @Test func aLabelButtonShowsItsTitleAndTheOthersStayIcons() throws {
        component.didReceive(message: message("toolbar", "connect", Self.labelled))

        let items = try #require(screen.toolbarItems)
        #expect(items[4].title == "Move")
        #expect(items[4].image == nil)
        #expect(items[0].image != nil)
        #expect(items[0].title == nil)
        #expect(items[2].image != nil)
    }

    @Test func turningALabelOnRebuildsTheItems() throws {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))
        let first = try #require(screen.toolbarItems?.last)

        component.didReceive(message: message("toolbar", "connect", Self.labelled))

        let move = try #require(screen.toolbarItems?.last)
        #expect(move !== first)
        #expect(move.title == "Move")
    }

    @Test func withoutAPrimaryThereIsNoSpace() throws {
        component.didReceive(message: message("toolbar", "connect", #"{"items":[{"title":"Call","iosIcon":"phone"}]}"#))

        #expect(screen.toolbarItems?.count == 1)
    }

    @Test func theSameItemsTwiceKeepTheItems() throws {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))
        let first = try #require(screen.toolbarItems?.first)

        component.didReceive(message: message("toolbar", "connect", Self.toolbar))

        #expect(screen.toolbarItems?.first === first)
    }

    @Test func disconnectRemovesTheToolbar() {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))

        component.didReceive(message: message("toolbar", "disconnect"))

        #expect(screen.toolbarItems?.isEmpty ?? true)
        #expect(navigation.isToolbarHidden)
    }

    @Test func theToolbarHidesWhenTheScreenGoesAndComesBackWithIt() {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))

        navigation.pushViewController(UIViewController(), animated: false)
        component.viewWillDisappear()
        #expect(navigation.isToolbarHidden)

        navigation.popViewController(animated: false)
        component.viewWillAppear()
        #expect(!navigation.isToolbarHidden)
    }

    @Test func pushingAScreenWithoutAToolbarHidesIt() {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))
        #expect(!navigation.isToolbarHidden)

        // UIKit updates the stack before the old screen's viewWillDisappear.
        navigation.pushViewController(UIViewController(), animated: false)
        component.viewWillDisappear()

        #expect(navigation.isToolbarHidden)
    }

    @Test func goingToAScreenWithItsOwnToolbarKeepsIt() {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))
        let next = UIViewController()
        next.toolbarItems = [UIBarButtonItem(title: "Next", style: .plain, target: nil, action: nil)]

        navigation.pushViewController(next, animated: false)
        component.viewWillDisappear()

        #expect(!navigation.isToolbarHidden)
    }

    @Test func aScreenBelowTheTopLeavesTheToolbarAlone() {
        navigation.pushViewController(UIViewController(), animated: false)

        component.didReceive(message: message("toolbar", "connect", Self.toolbar))

        #expect(navigation.isToolbarHidden)
        #expect(screen.toolbarItems?.count == 5)
    }

    @available(iOS 16.0, *) // performWithSender
    @Test func tappingAnItemRepliesWithItsIndex() async throws {
        component.didReceive(message: message("toolbar", "connect", Self.toolbar))
        let move = try #require(screen.toolbarItems?.last?.primaryAction)

        move.performWithSender(nil, target: nil)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(bridge.replies.last?.event == "connect")
        #expect(bridge.replies.last?.jsonData == #"{"index":1}"#)
    }
}
