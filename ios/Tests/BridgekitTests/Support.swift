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
    var webView: WKWebView?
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

func message(_ component: String, _ event: String, _ json: String = "{}", url: String = "https://example.test/agenda") -> Message {
    Message(id: UUID().uuidString, component: component, event: event,
            metadata: .init(url: url), jsonData: json)
}

let people = """
{"title":"Rita","items":[
  {"title":"Everyone","selected":false},
  {"title":"Rita","iosIcon":"person","selected":true},
  {"title":"Sign out","selected":false,"destructive":true}
]}
"""

/// Waits on the main actor until `condition` holds, checking every 10 ms,
/// for at most `timeout` seconds. A fixed sleep races a busy simulator on
/// CI; this returns as soon as the work is done and only fails if it never is.
/// The suites all run on the main actor at once, and on a CI runner one test
/// can wait there for tens of seconds (a WKWebView being made, say), so the
/// limit is generous: it costs nothing when the work finishes.
@MainActor
func eventually(timeout: TimeInterval = 60, _ condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
        try await Task.sleep(nanoseconds: 10_000_000)
    }
}
