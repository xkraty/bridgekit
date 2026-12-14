import Foundation
import HotwireNative
import Testing
import Vision
@testable import Bridgekit

@MainActor
struct ScanTests {
    @Test func decodesTheScanMessage() throws {
        let request = try #require(message("scan", "scan", #"{"formats":["qr","ean13"]}"#).data() as Scan.Request?)
        #expect(request.formats == ["qr", "ean13"])

        let bare = try #require(message("scan", "scan", "{}").data() as Scan.Request?)
        #expect(bare.formats.isEmpty)
    }

    @Test func noFormatsReadsEverything() {
        let all = Scan.symbologies(for: [])
        #expect(all.contains(.qr))
        #expect(all.contains(.ean13))
        #expect(all.contains(.itf14))
    }

    @Test func readsOnlyTheFormatsAskedFor() {
        let symbologies = Scan.symbologies(for: ["ean13", "code39"])
        #expect(symbologies.contains(.ean13))
        #expect(symbologies.contains(.code39FullASCII))
        #expect(!symbologies.contains(.qr))
    }

    @Test func namesTheFormatRead() {
        #expect(Scan.format(of: .qr) == "qr")
        #expect(Scan.format(of: .microQR) == "qr")
        #expect(Scan.format(of: .i2of5) == "itf")
        #expect(Scan.format(of: .gs1DataBar) == nil)
    }

    @Test func theReplyLeavesOutWhatItLacks() throws {
        let json = try String(decoding: JSONEncoder().encode(Scan.Reply(status: "cancelled")), as: UTF8.self)
        #expect(json == #"{"status":"cancelled"}"#)
    }

    @Test func aSessionAnswersOnce() {
        var replies: [Scan.Reply] = []
        let session = Scan.Session { replies.append($0) }
        session.finish(Scan.Reply(status: "scanned", value: "42", format: "qr"))
        session.finish(Scan.Reply(status: "cancelled"))
        #expect(replies == [Scan.Reply(status: "scanned", value: "42", format: "qr")])
    }

    @Test func theOutlineGoesThroughTheCodesCorners() {
        // A tilted code: the outline keeps its shape, not a box around it.
        let corners = [CGPoint(x: 100, y: 80), CGPoint(x: 220, y: 110), CGPoint(x: 190, y: 230), CGPoint(x: 70, y: 200)]
        let path = Scan.Outline.path(through: corners)
        let box = path.boundingBoxOfPath
        #expect(box.minX > 70 && box.minX < 76)
        #expect(box.maxX < 220 && box.maxX > 214)
        #expect(path.contains(CGPoint(x: 145, y: 155)))
        #expect(!path.contains(CGPoint(x: 75, y: 85)))
    }

    @Test func anOutlineNeedsFourCorners() {
        #expect(Scan.Outline.path(through: [.zero, CGPoint(x: 1, y: 1)]).isEmpty)
    }

    @Test func aReadCodeIsNotReadAgain() {
        let session = Scan.Session { _ in }
        #expect(!session.read)
        session.read = true
        #expect(session.read)
    }

    @Test func theViewfinderIsSquareForCodesAndWideForBarcodes() {
        let screen = CGRect(x: 0, y: 0, width: 393, height: 800)
        let square = Scan.viewfinderFrame(in: screen, wide: false)
        #expect(square.width == 260 && square.height == 260)
        #expect(abs(square.midX - screen.midX) < 1)
        #expect(square.midY < screen.midY)

        let wide = Scan.viewfinderFrame(in: screen, wide: true)
        #expect(wide.width > wide.height)
        #expect(wide.width <= screen.width - 64)
    }

    @Test func onlyBarcodesMakeItWide() {
        #expect(Scan.isLinearOnly(["ean13", "code128"]))
        #expect(!Scan.isLinearOnly(["ean13", "qr"]))
        #expect(!Scan.isLinearOnly([]))
    }

    @Test func theViewfinderReadsOnlyInsideIt() {
        let viewfinder = Scan.Viewfinder(wide: false)
        var region: CGRect?
        viewfinder.onLayout = { region = $0 }
        viewfinder.frame = CGRect(x: 0, y: 0, width: 393, height: 800)
        viewfinder.layoutIfNeeded()
        #expect(region == Scan.viewfinderFrame(in: viewfinder.bounds, wide: false))
        #expect(!viewfinder.isUserInteractionEnabled)
    }
}
