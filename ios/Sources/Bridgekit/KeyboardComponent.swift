//
//  KeyboardComponent.swift
//  Bridgekit
//
//  The native half of "keyboard": turns off the input accessory toolbar
//  (↑ ↓ Done) WKWebView puts above the keyboard. The web half is
//  bridgekit--keyboard (rendered by Bridgekit::Keyboard); contract in
//  docs/components/keyboard.md.
//
//  Web → native:
//    "connect"    { toolbar: false }  turn it off (toolbar: true turns it back on)
//    "disconnect" turn it back on
//  No reply.
//
//  WKWebView has no switch for it. The bar is the inputAccessoryView of the
//  web view's content view (a private WKContentView), so that view gets a
//  runtime subclass whose inputAccessoryView is nil, and gets its own class
//  back on disconnect. No private selector is called. If a future iOS
//  changes the view, nothing breaks: the bar just shows. The web view is the
//  one the navigator's screens share, so turning it back on matters.
//

import HotwireNative
import ObjectiveC
import UIKit
import WebKit

public final class KeyboardComponent: BridgeComponent {
    override public nonisolated class var name: String { "keyboard" }

    private weak var webView: WKWebView?

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: KeyboardAccessory.Request = message.data(), let webView = delegate?.webView else { return }
            KeyboardAccessory.setHidden(!request.toolbar, in: webView)
            self.webView = request.toolbar ? nil : webView
        case "disconnect":
            // The page that turned it off may have left while another
            // screen holds the shared web view: that screen's component
            // gets the message, so the web view it has now comes back too.
            for webView in [webView, delegate?.webView].compactMap({ $0 }) {
                KeyboardAccessory.setHidden(false, in: webView)
            }
            webView = nil
        default:
            logger.warning("Unknown keyboard event: \(message.event)")
        }
    }
}

@MainActor
enum KeyboardAccessory {
    struct Request: Decodable {
        var toolbar = true

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            toolbar = try container.decodeIfPresent(Bool.self, forKey: .toolbar) ?? true
        }

        private enum CodingKeys: String, CodingKey {
            case toolbar
        }
    }

    private static let prefix = "BridgekitNoAccessory_"
    private static var subclasses: [ObjectIdentifier: AnyClass] = [:]

    /// The view whose inputAccessoryView is the bar: WKContentView.
    static func contentView(of webView: WKWebView) -> UIView? {
        webView.scrollView.subviews.first { NSStringFromClass(type(of: $0)).hasPrefix("WKContent") }
            ?? webView.scrollView.subviews.first { NSStringFromClass(type(of: $0)).hasPrefix(prefix) }
    }

    static func isHidden(in webView: WKWebView) -> Bool {
        contentView(of: webView).map { NSStringFromClass(type(of: $0)).hasPrefix(prefix) } ?? false
    }

    /// Idempotent: hiding twice, or showing what shows, does nothing.
    static func setHidden(_ hidden: Bool, in webView: WKWebView) {
        guard let view = contentView(of: webView), hidden != isHidden(in: webView) else { return }

        if hidden {
            guard let subclass = subclass(of: type(of: view)) else { return }
            object_setClass(view, subclass)
        } else if let original = class_getSuperclass(type(of: view)) {
            object_setClass(view, original)
        }
        if view.isFirstResponder { view.reloadInputViews() }
    }

    private static func subclass(of original: AnyClass) -> AnyClass? {
        let key = ObjectIdentifier(original)
        if let existing = subclasses[key] { return existing }

        let name = prefix + NSStringFromClass(original)
        let subclass: AnyClass
        if let registered = NSClassFromString(name) {
            subclass = registered
        } else {
            guard let allocated = objc_allocateClassPair(original, name, 0) else { return nil }
            let selector = #selector(getter: UIResponder.inputAccessoryView)
            guard let method = class_getInstanceMethod(UIResponder.self, selector) else { return nil }
            let noAccessory: @convention(block) (AnyObject) -> UIView? = { _ in nil }
            class_addMethod(allocated, selector, imp_implementationWithBlock(noAccessory), method_getTypeEncoding(method))
            objc_registerClassPair(allocated)
            subclass = allocated
        }
        subclasses[key] = subclass
        return subclass
    }
}
