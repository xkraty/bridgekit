import Testing
import UIKit
@testable import Bridgekit

@MainActor
@Suite(.serialized)
struct ColorTests {
    func rgba(_ color: UIColor?) -> [Int]? {
        guard let color else { return nil }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b, a].map { Int(($0 * 255).rounded()) }
    }

    @Test func hexInThreeSixOrEightDigits() {
        #expect(rgba(Bridgekit.color(named: "#d33")) == [221, 51, 51, 255])
        #expect(rgba(Bridgekit.color(named: "#804F9F")) == [128, 79, 159, 255])
        #expect(rgba(Bridgekit.color(named: " #00000080 ")) == [0, 0, 0, 128])
    }

    @Test func nothingReadableIsNoColour() {
        #expect(Bridgekit.color(named: nil) == nil)
        #expect(Bridgekit.color(named: "") == nil)
        #expect(Bridgekit.color(named: "#12") == nil)
        #expect(Bridgekit.color(named: "#zzzzzz") == nil)
        #expect(Bridgekit.color(named: "NoSuchColour") == nil)
    }

    @Test func aNameIsAColourSet() {
        let bundle = Bundle.module
        #expect(Bridgekit.color(named: "tint", in: bundle) != nil)
    }

    @Test func thePagesColourWinsOverTheAppsDefault() {
        let original = Bridgekit.tint
        defer { Bridgekit.tint = original }

        Bridgekit.tint = .red
        #expect(rgba(Bridgekit.tint("#00f")) == [0, 0, 255, 255])
        #expect(Bridgekit.tint(nil) == .red)
        #expect(Bridgekit.tint("NoSuchColour") == .red)

        Bridgekit.tint = nil
        #expect(Bridgekit.tint(nil) == nil)
    }

    @Test func buttonsCarryTheirColour() {
        let item = NavButtons.item(for: .init(title: "Delete", color: "#f00")) {}
        #expect(rgba(item.tintColor) == [255, 0, 0, 255])

        let plain = NavButtons.item(for: .init(title: "Save")) {}
        #expect(plain.tintColor == nil)
    }
}
