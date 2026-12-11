import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct TitleMenuTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: TitleMenuComponent

    init() {
        bridge = FakeBridge(destination: screen)
        component = TitleMenuComponent(destination: screen, delegate: bridge)
    }

    @Test func connectTurnsTheTitleIntoAMenuButton() throws {
        component.didReceive(message: message("title-menu", "connect", people))

        let button = try #require(screen.navigationItem.titleView as? UIButton)
        #expect(button.configuration?.title == "Rita")
        #expect(button.showsMenuAsPrimaryAction)
        #expect(button.menu?.children.count == 3)
    }

    @Test func theSameMenuTwiceKeepsTheButton() throws {
        component.didReceive(message: message("title-menu", "connect", people))
        let first = try #require(screen.navigationItem.titleView)

        component.didReceive(message: message("title-menu", "connect", people))

        #expect(screen.navigationItem.titleView === first)
    }

    @Test func changedItemsRebuildTheButton() throws {
        component.didReceive(message: message("title-menu", "connect", people))
        let first = try #require(screen.navigationItem.titleView)

        component.didReceive(message: message("title-menu", "connect", #"{"title":"Javi","items":[{"title":"Javi","selected":true}]}"#))

        #expect(screen.navigationItem.titleView !== first)
        #expect((screen.navigationItem.titleView as? UIButton)?.configuration?.title == "Javi")
    }

    @Test func withoutATitleTheScreenKeepsItsOwn() throws {
        screen.title = "Agenda"
        component.didReceive(message: message("title-menu", "connect", #"{"title":null,"items":[{"title":"Everyone"}]}"#))

        #expect((screen.navigationItem.titleView as? UIButton)?.configuration?.title == "Agenda")
    }

    @Test func disconnectPutsThePlainTitleBack() {
        component.didReceive(message: message("title-menu", "connect", people))
        component.didReceive(message: message("title-menu", "disconnect"))

        #expect(screen.navigationItem.titleView == nil)
    }

    @Test func disconnectLeavesAnotherTitleViewAlone() {
        component.didReceive(message: message("title-menu", "connect", people))
        let other = UIView()
        screen.navigationItem.titleView = other

        component.didReceive(message: message("title-menu", "disconnect"))

        #expect(screen.navigationItem.titleView === other)
    }

    @Test func itemsBecomeActionsWithStateAndAttributes() throws {
        let picker = try JSONDecoder().decode(Picker.self, from: Data(people.utf8))
        let actions = TitleMenu.menu(for: picker.items) { _ in }.children.compactMap { $0 as? UIAction }

        #expect(actions.map(\.title) == ["Everyone", "Rita", "Sign out"])
        #expect(actions.map(\.state) == [.off, .on, .off])
        #expect(actions[2].attributes.contains(.destructive))
        #expect(actions[1].image != nil)
        #expect(actions[0].image == nil)
    }

    @available(iOS 16.0, *) // performWithSender
    @Test func choosingAnItemRepliesWithItsIndex() async throws {
        component.didReceive(message: message("title-menu", "connect", people))
        let button = try #require(screen.navigationItem.titleView as? UIButton)
        let rita = try #require(button.menu?.children[1] as? UIAction)

        rita.performWithSender(nil, target: nil)
        await Task.yield()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(bridge.replies.last?.event == "connect")
        #expect(bridge.replies.last?.jsonData == #"{"index":1}"#)
    }
}
