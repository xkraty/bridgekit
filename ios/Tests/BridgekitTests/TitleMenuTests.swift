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

    @Test(arguments: ["center", "leading"])
    func otherItemsUnderTheSameTitleKeepTheButton(placement: String) throws {
        let menu = { (detail: String) in
            #"{"title":"Rita","placement":"\#(placement)","items":[{"title":"Rita","detail":"\#(detail)","selected":true}]}"#
        }
        component.didReceive(message: message("title-menu", "connect", menu("3 bookings")))
        let first = try #require(screen.navigationItem.titleView)

        component.didReceive(message: message("title-menu", "connect", menu("4 bookings")))

        #expect(screen.navigationItem.titleView === first)
        let button = try #require((first as? LeadingTitle)?.button ?? first as? UIButton)
        #expect((button.menu?.children.first as? UIAction)?.subtitle == "4 bookings")
    }

    @Test func anotherTitleRebuildsTheButton() throws {
        component.didReceive(message: message("title-menu", "connect", people))
        let first = try #require(screen.navigationItem.titleView)

        component.didReceive(message: message("title-menu", "connect", #"{"title":"Javi","items":[{"title":"Javi","selected":true}]}"#))

        #expect(screen.navigationItem.titleView !== first)
        #expect((screen.navigationItem.titleView as? UIButton)?.configuration?.title == "Javi")
    }

    @Test func aDetailIsTheItemsSubtitle() throws {
        component.didReceive(message: message("title-menu", "connect", #"{"title":"Rita","items":[{"title":"Rita","detail":"3 bookings"},{"title":"Javi"}]}"#))

        let actions = try #require((screen.navigationItem.titleView as? UIButton)?.menu?.children as? [UIAction])
        #expect(actions.map(\.subtitle) == ["3 bookings", nil])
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

    @Test func leadingFillsTheBarWithTheButtonAgainstItsLeadingEdge() throws {
        let other = UIBarButtonItem(title: "Other", style: .plain, target: nil, action: nil)
        screen.navigationItem.leftBarButtonItems = [other]

        component.didReceive(message: message("title-menu", "connect", leading))

        let title = try #require(screen.navigationItem.titleView as? LeadingTitle)
        #expect(title.intrinsicContentSize.width >= 10_000) // as wide as the bar lets it be
        #expect(title.contentCompressionResistancePriority(for: .horizontal) < .defaultHigh)
        #expect(title.button.configuration?.title == "María del Carmen")
        #expect(title.button.configuration?.image != nil) // the chevron
        #expect(title.button.configuration?.titleLineBreakMode == .byTruncatingTail)
        #expect(title.button.menu?.children.count == 2)
        #expect(screen.navigationItem.leftBarButtonItems?.map { $0 } == [other])
    }

    @Test func aLongLeadingTitleTruncatesAndKeepsTheChevron() throws {
        component.didReceive(message: message("title-menu", "connect", leading))
        let title = try #require(screen.navigationItem.titleView as? LeadingTitle)

        title.frame = CGRect(x: 0, y: 0, width: 120, height: 44)
        title.layoutIfNeeded()

        #expect(title.button.frame.minX == 0)
        #expect(title.button.frame.maxX <= 120)
    }

    @Test func theSameLeadingMenuTwiceKeepsTheTitleView() throws {
        component.didReceive(message: message("title-menu", "connect", leading))
        let first = try #require(screen.navigationItem.titleView)

        component.didReceive(message: message("title-menu", "connect", leading))

        #expect(screen.navigationItem.titleView === first)
    }

    @Test func movingTheMenuToTheCentreMakesTheButtonTheTitleView() throws {
        component.didReceive(message: message("title-menu", "connect", leading))
        component.didReceive(message: message("title-menu", "connect", people))

        #expect((screen.navigationItem.titleView as? UIButton)?.configuration?.title == "Rita")
    }

    @Test func disconnectTakesTheLeadingMenuAway() {
        component.didReceive(message: message("title-menu", "connect", leading))
        component.didReceive(message: message("title-menu", "disconnect"))

        #expect(screen.navigationItem.titleView == nil)
    }

    @Test func anUnknownPlacementIsCentred() throws {
        component.didReceive(message: message("title-menu", "connect", #"{"title":"Rita","placement":"trailing","items":[{"title":"Rita"}]}"#))

        #expect(screen.navigationItem.titleView is UIButton)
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

private let leading = """
{"title":"María del Carmen","placement":"leading","items":[
  {"title":"Everyone","selected":false},
  {"title":"María del Carmen","selected":true}
]}
"""
