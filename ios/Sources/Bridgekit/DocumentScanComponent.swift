//
//  DocumentScanComponent.swift
//  Bridgekit
//
//  The native half of "document-scan": VisionKit's document camera (edges
//  found, perspective fixed, several pages), its pages handed to the page
//  as one PDF or as JPEGs. The web half is bridgekit--document-scan
//  (rendered by Bridgekit::DocumentScan); contract in
//  docs/components/document-scan.md.
//
//  Web → native:
//    "scan"  { format: "pdf" | "jpeg", filename }
//  Native → web, the reply:
//    { status: "scanned" | "cancelled" | "denied" | "unavailable",
//      files?: [{ name, type, data }], pages? }  data in base64
//
//  Each page is scaled to at most 2000 px on its long side and compressed
//  as JPEG (quality 0.7), about 300 KB a page; the PDF embeds those JPEGs
//  at 150 dpi. The camera needs NSCameraUsageDescription in the app's
//  Info.plist.
//

import HotwireNative
import UIKit
import VisionKit

public final class DocumentScanComponent: BridgeComponent {
    override public nonisolated class var name: String { "document-scan" }

    private var session: DocumentScan.Session?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "scan":
            let request: DocumentScan.Request = message.data() ?? DocumentScan.Request(format: "pdf", filename: "scan")
            Task { await scan(request, for: message) }
        default:
            logger.warning("Unknown document-scan event: \(message.event)")
        }
    }

    private func scan(_ request: DocumentScan.Request, for message: Message) async {
        guard session == nil else { return }
        guard VNDocumentCameraViewController.isSupported else { return answer(message, .init(status: "unavailable")) }
        guard await Camera.access() else { return answer(message, .init(status: "denied")) }
        guard let presenter = viewController.map(Confirm.topmost) else { return answer(message, .init(status: "unavailable")) }

        let camera = VNDocumentCameraViewController()
        let session = DocumentScan.Session { [weak self] pages in
            self?.session = nil
            guard let pages else {
                self?.answer(message, .init(status: "cancelled"))
                return
            }
            Task {
                let reply = await Task.detached(priority: .userInitiated) {
                    DocumentScan.reply(for: pages, request: request)
                }.value
                self?.answer(message, reply)
            }
        }
        camera.delegate = session
        self.session = session
        presenter.present(camera, animated: true)
    }

    private func answer(_ message: Message, _ answer: DocumentScan.Reply) {
        reply(with: message.replacing(data: answer))
    }
}

enum DocumentScan {
    struct Request: Decodable, Sendable {
        var format: String
        var filename: String
    }

    struct File: Encodable, Equatable, Sendable {
        let name: String
        let type: String
        let data: String
    }

    struct Reply: Encodable, Equatable, Sendable {
        var status: String
        var files: [File]?
        var pages: Int?
    }

    static let longSide: CGFloat = 2000
    static let quality: CGFloat = 0.7
    static let dpi: CGFloat = 150

    /// The page's size in pixels, its long side at most `longSide`.
    static func scaled(_ size: CGSize, longSide: CGFloat = longSide) -> CGSize {
        let long = max(size.width, size.height)
        guard long > longSide, long > 0 else { return CGSize(width: size.width.rounded(), height: size.height.rounded()) }
        let scale = longSide / long
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    /// A page as JPEG, scaled.
    static func jpeg(_ image: UIImage) -> Data? {
        let size = scaled(CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: quality)
    }

    /// One PDF of the JPEG pages, each page sized at `dpi`. Drawing a
    /// JPEG-backed image keeps its compressed data in the PDF.
    static func pdf(_ jpegs: [Data]) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: .zero)
        return renderer.pdfData { context in
            for data in jpegs {
                guard let image = UIImage(data: data) else { continue }
                let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
                let bounds = CGRect(x: 0, y: 0, width: pixels.width * 72 / dpi, height: pixels.height * 72 / dpi)
                context.beginPage(withBounds: bounds, pageInfo: [:])
                image.draw(in: bounds)
            }
        }
    }

    static func reply(for pages: [UIImage], request: Request) -> Reply {
        let jpegs = pages.compactMap(jpeg)
        guard !jpegs.isEmpty else { return Reply(status: "unavailable") }
        let name = request.filename.isEmpty ? "scan" : request.filename

        if request.format == "jpeg" {
            let files = jpegs.enumerated().map { index, data in
                File(name: jpegs.count == 1 ? "\(name).jpg" : "\(name)-\(index + 1).jpg", type: "image/jpeg", data: data.base64EncodedString())
            }
            return Reply(status: "scanned", files: files, pages: jpegs.count)
        }
        let file = File(name: "\(name).pdf", type: "application/pdf", data: pdf(jpegs).base64EncodedString())
        return Reply(status: "scanned", files: [file], pages: jpegs.count)
    }

    /// The camera's delegate: the pages, or nil when cancelled or failed.
    @MainActor
    final class Session: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        private var onFinish: (([UIImage]?) -> Void)?

        init(onFinish: @escaping ([UIImage]?) -> Void) {
            self.onFinish = onFinish
        }

        func finish(_ pages: [UIImage]?) {
            guard let onFinish else { return }
            self.onFinish = nil
            onFinish(pages)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            controller.dismiss(animated: true)
            finish(pages)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            controller.dismiss(animated: true)
            finish(nil)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            logger.warning("document-scan: failed: \(error.localizedDescription)")
            controller.dismiss(animated: true)
            finish(nil)
        }
    }
}
