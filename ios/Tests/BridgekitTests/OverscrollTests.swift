import Testing
import UIKit
import WebKit
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct OverscrollTests {
    @Test func onlyTheEdgesHaveAColour() {
        #expect(Overscroll.edge(offset: -150, from: -100, to: 900) == .top)
        #expect(Overscroll.edge(offset: -100, from: -100, to: 900) == .top)
        #expect(Overscroll.edge(offset: 300, from: -100, to: 900) == nil)
        #expect(Overscroll.edge(offset: 900, from: -100, to: 900) == nil)
        #expect(Overscroll.edge(offset: 950, from: -100, to: 900) == .bottom)
        // Shorter than the screen.
        #expect(Overscroll.edge(offset: -100, from: -100, to: -300) == .top)
        #expect(Overscroll.edge(offset: -60, from: -100, to: -300) == .bottom)
    }

    @Test func aColourCanDifferInDarkMode() {
        let color = Overscroll.color("#FFFFFF", dark: "#000000")
        #expect(color?.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) == Bridgekit.color(named: "#000000"))
        #expect(color?.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)) == Bridgekit.color(named: "#FFFFFF"))
        #expect(Overscroll.color("nothing", dark: nil) == nil)
    }

    @Test func paintsWhilePageShowsAndGivesTheWebViewBack() {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
        bridge.webView = webView
        let component = OverscrollComponent(destination: screen, delegate: bridge)
        defer { withExtendedLifetime(bridge) {} }
        let own = rgb(webView.underPageBackgroundColor)

        component.didReceive(message: message("overscroll", "connect", ##"{"top":"#FF0000","bottom":"#0000FF"}"##))
        #expect(rgb(webView.underPageBackgroundColor) == [255, 0, 0])

        webView.scrollView.contentSize = CGSize(width: 300, height: 2000)
        webView.scrollView.contentOffset.y = 700
        #expect(rgb(webView.underPageBackgroundColor) == own)
        webView.scrollView.contentOffset.y = 1500
        #expect(rgb(webView.underPageBackgroundColor) == [0, 0, 255])
        webView.scrollView.contentOffset.y = 0
        #expect(rgb(webView.underPageBackgroundColor) == [255, 0, 0])

        component.didReceive(message: message("overscroll", "disconnect"))
        #expect(rgb(webView.underPageBackgroundColor) == own)
    }

    private func rgb(_ color: UIColor) -> [Int] {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b].map { Int(($0 * 255).rounded()) }
    }
}
