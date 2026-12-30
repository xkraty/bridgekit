import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct LogoTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: LogoComponent
    static let connect = #"{"light":"https://example.test/logo.png","dark":"https://example.test/logo-dark.png","label":"Example"}"#

    init() {
        bridge = FakeBridge(destination: screen)
        component = LogoComponent(destination: screen, delegate: bridge)
        Logo.clearCache()
        Logo.fetch = { url in Self.png(width: url.lastPathComponent.contains("dark") ? 90 : 120, height: 40) }
    }

    /// An invented sample logo: a plain filled rectangle.
    static func png(width: CGFloat, height: CGFloat) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: width, height: height)).pngData { context in
            UIColor.systemYellow.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    private func settle() async throws {
        try await Task.sleep(nanoseconds: 100_000_000)
    }

    @Test func decodesTheConnectMessage() throws {
        let request = try #require(message("logo", "connect", Self.connect).data() as Logo.Request?)

        #expect(request.light.absoluteString == "https://example.test/logo.png")
        #expect(request.dark?.absoluteString == "https://example.test/logo-dark.png")
        #expect(request.label == "Example")
    }

    @Test func connectShowsTheLogoAsTheTitleWithTheLabel() async throws {
        component.didReceive(message: message("logo", "connect", Self.connect))
        try await eventually { screen.navigationItem.titleView is UIImageView }

        let view = try #require(screen.navigationItem.titleView as? UIImageView)
        #expect(view.accessibilityLabel == "Example")
        #expect(view.accessibilityTraits.contains(.header))
        #expect(view.image?.imageAsset != nil)
    }

    @Test func withoutALabelVoiceOverReadsTheScreensTitle() async throws {
        screen.title = "Agenda"
        component.didReceive(message: message("logo", "connect", #"{"light":"https://example.test/logo.png"}"#))
        try await eventually { screen.navigationItem.titleView is UIImageView }

        #expect((screen.navigationItem.titleView as? UIImageView)?.accessibilityLabel == "Agenda")
    }

    @Test func itIs30PointsTallAndAsWideAsItsAspect() {
        let image = UIImage(data: Self.png(width: 120, height: 40), scale: 1)!
        #expect(Logo.size(for: image) == CGSize(width: 90, height: 30))

        let wide = UIImage(data: Self.png(width: 1000, height: 40), scale: 1)!
        #expect(Logo.size(for: wide).width == 200)
    }

    @Test func eachURLIsFetchedOnce() async throws {
        var fetched: [URL] = []
        Logo.fetch = { url in fetched.append(url); return Self.png(width: 120, height: 40) }

        component.didReceive(message: message("logo", "connect", Self.connect))
        try await eventually { screen.navigationItem.titleView is UIImageView }
        component.didReceive(message: message("logo", "disconnect"))
        component.didReceive(message: message("logo", "connect", Self.connect))
        try await eventually { screen.navigationItem.titleView is UIImageView }

        #expect(fetched.count == 2)
        #expect(screen.navigationItem.titleView is UIImageView)
    }

    @Test func theSameLogoTwiceKeepsTheView() async throws {
        component.didReceive(message: message("logo", "connect", Self.connect))
        try await eventually { screen.navigationItem.titleView is UIImageView }
        let first = try #require(screen.navigationItem.titleView)

        component.didReceive(message: message("logo", "connect", Self.connect))
        try await settle()

        #expect(screen.navigationItem.titleView === first)
    }

    @Test func aFailedDownloadKeepsThePlainTitle() async throws {
        Logo.fetch = { _ in throw URLError(.notConnectedToInternet) }

        component.didReceive(message: message("logo", "connect", Self.connect))
        try await settle()

        #expect(screen.navigationItem.titleView == nil)
    }

    @Test func disconnectPutsThePlainTitleBack() async throws {
        component.didReceive(message: message("logo", "connect", Self.connect))
        try await eventually { screen.navigationItem.titleView is UIImageView }
        component.didReceive(message: message("logo", "disconnect"))

        #expect(screen.navigationItem.titleView == nil)
    }

    @Test func aTitleMenuKeepsTheTitle() async throws {
        let menu = UIButton()
        screen.navigationItem.titleView = menu

        component.didReceive(message: message("logo", "connect", Self.connect))
        try await settle()
        component.didReceive(message: message("logo", "disconnect"))

        #expect(screen.navigationItem.titleView === menu)
    }
}
