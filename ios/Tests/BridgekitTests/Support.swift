import HotwireNative
import UIKit
import WebKit
@testable import Bridgekit

/// A web screen stand-in: what the components reach through
/// delegate.destination.
final class FakeScreen: UIViewController, BridgeDestination {}

/// Records the replies a component sends to the web.
@MainActor
final class FakeBridge: BridgingDelegate {
    let location = "https://example.test/agenda"
    weak var destination: BridgeDestination?
    var webView: WKWebView? { nil }
    private(set) var replies: [Message] = []

    init(destination: BridgeDestination) {
        self.destination = destination
    }

    func reply(with message: Message) async throws -> Bool {
        replies.append(message)
        return true
    }

    func webViewDidBecomeActive(_ webView: WKWebView) {}
    func webViewDidBecomeDeactivated() {}
    func onViewDidLoad() {}
    func onViewWillAppear() {}
    func onViewDidAppear() {}
    func onViewWillDisappear() {}
    func onViewDidDisappear() {}
    func component<C: BridgeComponent>() -> C? { nil }
    func bridgeDidInitialize() {}
    func bridgeDidReceiveMessage(_ message: Message) -> Bool { false }
}

func message(_ component: String, _ event: String, _ json: String = "{}") -> Message {
    Message(id: UUID().uuidString, component: component, event: event,
            metadata: .init(url: "https://example.test/agenda"), jsonData: json)
}

let people = """
{"title":"Rita","items":[
  {"title":"Todos","selected":false},
  {"title":"Rita","iosIcon":"person","selected":true},
  {"title":"Cerrar sesión","selected":false,"destructive":true}
]}
"""
