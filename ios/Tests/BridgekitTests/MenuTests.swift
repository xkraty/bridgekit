import HotwireNative
import Testing
import UIKit
import WebKit
@testable import Bridgekit

@MainActor
struct MenuTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: MenuComponent
    let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))

    static let show = """
    {"title":"10:30 Haircut","items":[
      {"title":"Move","iosIcon":"calendar","selected":false},
      {"title":"Done","selected":true},
      {"title":"Cancel booking","selected":false,"destructive":true}
    ],"rect":{"x":300,"y":120,"width":44,"height":32},"scroll":{"x":0,"y":400}}
    """

    init() {
        bridge = FakeBridge(destination: screen)
        bridge.webView = webView
        component = MenuComponent(destination: screen, delegate: bridge)
        window.addSubview(webView)
        window.isHidden = false
    }

    private var anchors: [MenuAnchor] { webView.scrollView.subviews.compactMap { $0 as? MenuAnchor } }

    @Test func decodesTheShowMessage() throws {
        let request = try #require(message("menu", "show", Self.show).data() as Menu.Request?)

        #expect(request.title == "10:30 Haircut")
        #expect(request.items.map(\.title) == ["Move", "Done", "Cancel booking"])
        #expect(request.rect == Menu.Request.Box(x: 300, y: 120, width: 44, height: 32))
        #expect(request.scroll == Menu.Request.Scroll(x: 0, y: 400))
    }

    @Test func theAnchorSitsOverTheElementInTheScrolledContent() throws {
        let request = try #require(message("menu", "show", Self.show).data() as Menu.Request?)

        #expect(Menu.frame(for: request, zoomScale: 1) == CGRect(x: 300, y: 520, width: 44, height: 32))
        #expect(Menu.frame(for: request, zoomScale: 2) == CGRect(x: 600, y: 1040, width: 88, height: 64))
    }

    @Test func theMenuIsTitleMenusWithAHeader() throws {
        let request = try #require(message("menu", "show", Self.show).data() as Menu.Request?)
        let menu = Menu.menu(for: request) { _ in }
        let actions = menu.children.compactMap { $0 as? UIAction }

        #expect(menu.title == "10:30 Haircut")
        #expect(actions.map(\.title) == ["Move", "Done", "Cancel booking"])
        #expect(actions[0].image != nil)
        #expect(actions[1].state == .on)
        #expect(actions[2].attributes.contains(.destructive))
    }

    @Test func showPutsAnAnchorWithTheMenuOverTheElement() throws {
        guard #available(iOS 17.4, *) else { return }
        component.didReceive(message: message("menu", "show", Self.show))

        let anchor = try #require(anchors.first)
        #expect(anchor.frame == CGRect(x: 300, y: 520, width: 44, height: 32))
        #expect(anchor.showsMenuAsPrimaryAction)
        #expect(anchor.menu?.children.count == 3)
    }

    @Test func aSecondShowReplacesTheAnchor() {
        guard #available(iOS 17.4, *) else { return }
        component.didReceive(message: message("menu", "show", Self.show))
        component.didReceive(message: message("menu", "show", Self.show))

        #expect(anchors.count == 1)
    }

    @Test func aWebViewOffScreenOpensNothing() {
        webView.removeFromSuperview()

        component.didReceive(message: message("menu", "show", Self.show))

        #expect(anchors.isEmpty)
    }

    @Test func anAnchorWhoseMenuNeverOpenedLeaves() async throws {
        let anchor = MenuAnchor(frame: .zero)
        webView.scrollView.addSubview(anchor)

        anchor.removeUnlessShown(after: 0.05)
        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(anchor.superview == nil)
    }

    @Test func anAnchorWhoseMenuNeverOpenedFallsBack() async throws {
        let anchor = MenuAnchor(frame: .zero)
        webView.scrollView.addSubview(anchor)
        var fellBack = false

        anchor.removeUnlessShown(after: 0.05) { fellBack = true }
        try await Task.sleep(nanoseconds: 200_000_000)

        #expect(fellBack)
    }

    @available(iOS 16.0, *) // performWithSender
    @Test func choosingAnItemRepliesToThatShowWithItsIndex() async throws {
        guard #available(iOS 17.4, *) else { return }
        let show = message("menu", "show", Self.show)
        component.didReceive(message: show)
        let move = try #require(anchors.first?.menu?.children[0] as? UIAction)

        move.performWithSender(nil, target: nil)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(bridge.replies.last?.id == show.id)
        #expect(bridge.replies.last?.jsonData == #"{"index":0}"#)
    }

    @Test func beforeIOS17_4ItIsAnActionSheet() async throws {
        let request = Menu.Request(title: "10:30", cancel: "Close", items: [
            Picker.Item(title: "Move"), Picker.Item(title: "Done", selected: true), Picker.Item(title: "Delete", destructive: true)
        ])
        var chosen: Int?
        let sheet = Menu.sheet(for: request) { chosen = $0 }

        #expect(sheet.preferredStyle == .actionSheet)
        #expect(sheet.title == "10:30")
        #expect(sheet.actions.map(\.title) == ["Move", "✓ Done", "Delete", "Close"])
        #expect(sheet.actions.map(\.style) == [.default, .default, .destructive, .cancel])
        tap(sheet.actions[2])
        #expect(chosen == 2)
    }
}
