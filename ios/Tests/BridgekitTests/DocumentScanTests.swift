import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct DocumentScanTests {
    let page: UIImage = {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 2480, height: 3508), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2480, height: 3508))
        }
    }()

    @Test func decodesTheScanMessage() throws {
        let request = try #require(message("document-scan", "scan", #"{"format":"jpeg","filename":"receipt"}"#).data() as DocumentScan.Request?)
        #expect(request.format == "jpeg")
        #expect(request.filename == "receipt")
    }

    @Test func scalesTheLongSideDown() {
        #expect(DocumentScan.scaled(CGSize(width: 2480, height: 3508)) == CGSize(width: 1414, height: 2000))
        #expect(DocumentScan.scaled(CGSize(width: 800, height: 600)) == CGSize(width: 800, height: 600))
    }

    @Test func aPDFHasOnePagePerScan() throws {
        let reply = DocumentScan.reply(for: [page, page], request: .init(format: "pdf", filename: "receipt"))
        let file = try #require(reply.files?.first)

        #expect(reply.status == "scanned")
        #expect(reply.pages == 2)
        #expect(file.name == "receipt.pdf")
        #expect(file.type == "application/pdf")
        let pdf = try #require(Data(base64Encoded: file.data))
        #expect(pdf.starts(with: Data("%PDF".utf8)))
        #expect(CGPDFDocument(CGDataProvider(data: pdf as CFData)!)?.numberOfPages == 2)
    }

    @Test func jpegsAreOneFilePerPage() {
        let reply = DocumentScan.reply(for: [page, page], request: .init(format: "jpeg", filename: "receipt"))
        #expect(reply.files?.map(\.name) == ["receipt-1.jpg", "receipt-2.jpg"])
        #expect(reply.files?.allSatisfy { $0.type == "image/jpeg" } == true)

        let one = DocumentScan.reply(for: [page], request: .init(format: "jpeg", filename: ""))
        #expect(one.files?.map(\.name) == ["scan.jpg"])
    }
}
