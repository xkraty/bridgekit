//
//  PreviewComponent.swift
//  Bridgekit
//
//  The native half of "preview": a link to a file (a PDF, an image, a
//  spreadsheet) opens in Quick Look, with its share button, rather than in
//  the web view. The web half is bridgekit--preview (put on a link by
//  Bridgekit::Preview.data); contract in docs/components/preview.md.
//
//  Web → native:
//    "open"  { url, filename? }
//  Native → web, the reply:
//    { status: "shown" | "failed" }
//
//  The web view downloads the file itself (WKWebView.startDownload, iOS
//  14.5+), so the page's cookies and session go with it. The file waits in
//  the temporary folder while it is shown and is deleted afterwards.
//

import HotwireNative
import QuickLook
import UIKit
import WebKit

public final class PreviewComponent: BridgeComponent {
    override public nonisolated class var name: String { "preview" }

    private var download: Preview.Download?
    private var shown: Preview.Shown?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "open":
            guard let request: Preview.Request = message.data() else { return }
            open(request, for: message)
        default:
            logger.warning("Unknown preview event: \(message.event)")
        }
    }

    private func open(_ request: Preview.Request, for message: Message) {
        guard download == nil else { return }
        guard #available(iOS 14.5, *), let url = URL(string: request.url), ["http", "https"].contains(url.scheme?.lowercased()),
              let webView = delegate?.webView else {
            return answer(message, "failed")
        }

        let download = Preview.Download(filename: request.filename) { [weak self] file in
            guard let self else { return }
            self.download = nil
            guard let file, let presenter = viewController.map(Confirm.topmost) else {
                file.map(Preview.remove)
                return answer(message, "failed")
            }
            let shown = Preview.Shown(file: file) { [weak self] in self?.shown = nil }
            self.shown = shown
            let quickLook = QLPreviewController()
            quickLook.dataSource = shown
            quickLook.delegate = shown
            presenter.present(quickLook, animated: true)
            answer(message, "shown")
        }
        self.download = download
        webView.startDownload(using: URLRequest(url: url)) { started in
            started.delegate = download
        }
    }

    private func answer(_ message: Message, _ status: String) {
        reply(with: message.replacing(data: Preview.Reply(status: status)))
    }
}

@MainActor
enum Preview {
    struct Request: Decodable {
        let url: String
        var filename: String?
    }

    struct Reply: Encodable, Equatable {
        let status: String
    }

    /// A file name safe to save: the page's, else the server's suggestion,
    /// with path separators and leading dots taken out.
    nonisolated static func filename(_ requested: String?, suggested: String) -> String {
        let name = [requested, suggested].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? ""
        let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return safe.isEmpty ? "file" : safe
    }

    /// A fresh folder of its own under the temporary folder, so two files of
    /// the same name never meet.
    nonisolated static func destination(for filename: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("bridgekit-preview", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(filename)
    }

    nonisolated static func remove(_ file: URL) {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    /// The web view's download: a file URL when it is saved, nil when the
    /// server refused it or it failed.
    @available(iOS 14.5, *)
    final class Download: NSObject, WKDownloadDelegate {
        private let filename: String?
        private var file: URL?
        private var onFinish: ((URL?) -> Void)?

        init(filename: String?, onFinish: @escaping (URL?) -> Void) {
            self.filename = filename
            self.onFinish = onFinish
        }

        private func finish(_ file: URL?) {
            guard let onFinish else { return }
            self.onFinish = nil
            onFinish(file)
        }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                      suggestedFilename: String, completionHandler: @escaping @MainActor @Sendable (URL?) -> Void) {
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                logger.warning("preview: the server answered \(http.statusCode)")
                completionHandler(nil)
                return finish(nil)
            }
            do {
                let file = try Preview.destination(for: Preview.filename(filename, suggested: suggestedFilename))
                self.file = file
                completionHandler(file)
            } catch {
                completionHandler(nil)
                finish(nil)
            }
        }

        func downloadDidFinish(_ download: WKDownload) {
            finish(file)
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            logger.warning("preview: the download failed: \(error.localizedDescription)")
            file.map(Preview.remove)
            finish(nil)
        }
    }

    /// Quick Look's data source for one file, which it deletes once closed.
    final class Shown: NSObject, @preconcurrency QLPreviewControllerDataSource, @preconcurrency QLPreviewControllerDelegate {
        let file: URL
        private let onClose: () -> Void

        init(file: URL, onClose: @escaping () -> Void) {
            self.file = file
            self.onClose = onClose
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            file as NSURL
        }

        func previewControllerDidDismiss(_ controller: QLPreviewController) {
            Preview.remove(file)
            onClose()
        }
    }
}
