import HotwireNative
import Testing
import UIKit
import WebKit
@testable import Bridgekit

@MainActor
struct KeyboardTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: KeyboardComponent
    let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))

    init() {
        bridge = FakeBridge(destination: screen)
        bridge.webView = webView
        component = KeyboardComponent(destination: screen, delegate: bridge)
    }

    @Test func findsTheWebViewsContentView() throws {
        let view = try #require(KeyboardAccessory.contentView(of: webView))
        #expect(NSStringFromClass(type(of: view)).hasPrefix("WKContent"))
    }

    @Test func connectTurnsTheToolbarOffAndDisconnectBringsItBack() throws {
        let view = try #require(KeyboardAccessory.contentView(of: webView))
        let original: AnyClass = type(of: view)

        component.didReceive(message: message("keyboard", "connect", #"{"toolbar":false}"#))
        #expect(KeyboardAccessory.isHidden(in: webView))
        #expect(view.inputAccessoryView == nil)
        #expect(view.isKind(of: original))

        component.didReceive(message: message("keyboard", "disconnect"))
        #expect(!KeyboardAccessory.isHidden(in: webView))
        #expect(type(of: view) == original)
    }

    @Test func turningItOffTwiceIsANoOp() throws {
        KeyboardAccessory.setHidden(true, in: webView)
        let hidden: AnyClass = try #require(KeyboardAccessory.contentView(of: webView)).classForCoder

        KeyboardAccessory.setHidden(true, in: webView)

        #expect(try #require(KeyboardAccessory.contentView(of: webView)).classForCoder == hidden)
        KeyboardAccessory.setHidden(false, in: webView)
        #expect(!KeyboardAccessory.isHidden(in: webView))
    }

    @Test func toolbarTrueLeavesItOn() {
        component.didReceive(message: message("keyboard", "connect", #"{"toolbar":true}"#))

        #expect(!KeyboardAccessory.isHidden(in: webView))
    }

    @Test func disconnectBringsBackTheWebViewAnotherScreenNowHolds() {
        KeyboardAccessory.setHidden(true, in: webView)

        component.didReceive(message: message("keyboard", "disconnect"))

        #expect(!KeyboardAccessory.isHidden(in: webView))
    }
}
