import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct NavButtonTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: NavButtonComponent

    static let buttons = """
    {"buttons":[
      {"title":"Cancel","side":"left","enabled":true},
      {"title":"Save","side":"right","enabled":false},
      {"title":"New","iosIcon":"plus","side":"right","enabled":true}
    ]}
    """

    init() {
        bridge = FakeBridge(destination: screen)
        component = NavButtonComponent(destination: screen, delegate: bridge)
    }

    @Test func connectPutsTheButtonsOnTheirSides() throws {
        component.didReceive(message: message("nav-button", "connect", Self.buttons))

        let left = try #require(screen.navigationItem.leftBarButtonItems)
        let right = try #require(screen.navigationItem.rightBarButtonItems)
        #expect(left.map(\.title) == ["Cancel"])
        // Right to left: "New" is the rightmost, as it reads last on the page.
        #expect(right.map(\.accessibilityLabel) == ["New", "Save"])
        #expect(screen.navigationItem.leftItemsSupplementBackButton)
    }

    @Test func anIconButtonShowsTheIconWithTheTitleAsItsLabel() throws {
        component.didReceive(message: message("nav-button", "connect", Self.buttons))
        let new = try #require(screen.navigationItem.rightBarButtonItems?.first)

        #expect(new.image != nil)
        #expect(new.title == nil)
        #expect(new.accessibilityLabel == "New")
    }

    @Test func theButtonThatIsOnIsSelected() {
        component.didReceive(message: message("nav-button", "connect", #"{"buttons":[{"title":"List","selected":true},{"title":"Grid"}]}"#))

        #expect(screen.navigationItem.rightBarButtonItems?.map(\.isSelected) == [false, true])
    }

    @Test func aDisabledButtonIsDisabled() throws {
        component.didReceive(message: message("nav-button", "connect", Self.buttons))

        #expect(screen.navigationItem.rightBarButtonItems?.last?.isEnabled == false)
    }

    @Test func theSameButtonsTwiceKeepTheItems() throws {
        component.didReceive(message: message("nav-button", "connect", Self.buttons))
        let first = try #require(screen.navigationItem.rightBarButtonItems?.first)

        component.didReceive(message: message("nav-button", "connect", Self.buttons))

        #expect(screen.navigationItem.rightBarButtonItems?.first === first)
        #expect(screen.navigationItem.rightBarButtonItems?.count == 2)
    }

    @Test func disconnectRemovesOnlyItsOwnButtons() {
        let mine = UIBarButtonItem(title: "App's", style: .plain, target: nil, action: nil)
        screen.navigationItem.rightBarButtonItems = [mine]
        component.didReceive(message: message("nav-button", "connect", Self.buttons))
        #expect(screen.navigationItem.rightBarButtonItems?.count == 3)

        component.didReceive(message: message("nav-button", "disconnect"))

        #expect(screen.navigationItem.rightBarButtonItems?.count == 1)
        #expect(screen.navigationItem.rightBarButtonItems?.first === mine)
        #expect(screen.navigationItem.leftBarButtonItems?.isEmpty ?? true)
    }

    @available(iOS 16.0, *) // performWithSender
    @Test func tappingAButtonRepliesWithItsIndex() async throws {
        component.didReceive(message: message("nav-button", "connect", Self.buttons))
        let new = try #require(screen.navigationItem.rightBarButtonItems?.first?.primaryAction)

        new.performWithSender(nil, target: nil)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(bridge.replies.last?.event == "connect")
        #expect(bridge.replies.last?.jsonData == #"{"index":2}"#)
    }

    @Test func aMenuButtonOpensAMenuOfItsItems() throws {
        component.didReceive(message: message("nav-button", "connect", """
        {"buttons":[{"title":"Actions","iosIcon":"ellipsis","items":[
          {"title":"Share","iosIcon":"square.and.arrow.up"},{"title":"Delete","destructive":true}
        ]}]}
        """))
        let actions = try #require(screen.navigationItem.rightBarButtonItems?.first)
        let menu = try #require(actions.menu)

        #expect(actions.accessibilityLabel == "Actions")
        #expect(actions.primaryAction == nil)
        #expect(menu.children.map(\.title) == ["Share", "Delete"])
        let delete = try #require(menu.children.last as? UIAction)
        #expect(delete.attributes.contains(.destructive))
    }

    @available(iOS 16.0, *) // performWithSender
    @Test func choosingAMenuItemRepliesWithTheButtonAndTheItem() throws {
        var chosen: Int?
        let button = NavButtons.Button(title: "Actions", items: [.init(title: "Share"), .init(title: "Delete", destructive: true)])
        let item = NavButtons.item(for: button, onTap: {}, onChoose: { chosen = $0 })
        let delete = try #require(item.menu?.children.last as? UIAction)

        delete.performWithSender(nil, target: nil)

        #expect(chosen == 1)
        // JSONEncoder's key order isn't fixed, so compare the decoded object.
        let reply = try JSONEncoder().encode(NavButtons.Choice(index: 2, item: 1))
        let object = try #require(try JSONSerialization.jsonObject(with: reply) as? [String: Int])
        #expect(object == ["index": 2, "item": 1])
    }
}
