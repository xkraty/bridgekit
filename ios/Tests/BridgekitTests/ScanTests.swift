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
}
