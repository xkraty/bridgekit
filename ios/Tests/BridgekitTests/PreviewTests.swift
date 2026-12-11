import Foundation
import HotwireNative
import Testing
@testable import Bridgekit

@MainActor
struct PreviewTests {
    @Test func decodesTheOpenMessage() throws {
        let request = try #require(message("preview", "open", #"{"url":"https://example.test/invoices/1.pdf","filename":"invoice.pdf"}"#).data() as Preview.Request?)
        #expect(request.url == "https://example.test/invoices/1.pdf")
        #expect(request.filename == "invoice.pdf")
    }

    @Test func namesTheFileSafely() {
        #expect(Preview.filename("ticket-42.pdf", suggested: "download.pdf") == "ticket-42.pdf")
        #expect(Preview.filename("  ", suggested: "invoice 7.pdf") == "invoice 7.pdf")
        #expect(Preview.filename(nil, suggested: "../../etc/passwd") == "-..-etc-passwd")
        #expect(Preview.filename(nil, suggested: "") == "file")
    }

    @Test func eachFileGetsAFolderOfItsOwn() throws {
        let one = try Preview.destination(for: "a.pdf")
        let two = try Preview.destination(for: "a.pdf")
        #expect(one != two)
        #expect(one.lastPathComponent == "a.pdf")
        #expect(FileManager.default.fileExists(atPath: one.deletingLastPathComponent().path))

        Preview.remove(one)
        #expect(!FileManager.default.fileExists(atPath: one.deletingLastPathComponent().path))
        Preview.remove(two)
    }

    @Test func aFileThatCantOpenFails() async throws {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = PreviewComponent(destination: screen, delegate: bridge)

        component.didReceive(message: message("preview", "open", #"{"url":"file:///etc/hosts"}"#))
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(bridge.replies.last?.jsonData == #"{"status":"failed"}"#)
    }
}
