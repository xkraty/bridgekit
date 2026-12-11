//
//  ScanComponent.swift
//  Bridgekit
//
//  The native half of "scan": a web button opens the camera, and the first
//  QR code or barcode read goes back to the page. The web half is
//  bridgekit--scan (rendered by Bridgekit::Scan); contract in
//  docs/components/scan.md.
//
//  Web → native:
//    "scan"  { formats: ["qr", "ean13", …] }  empty: every format
//  Native → web, the reply:
//    { status: "scanned" | "cancelled" | "denied" | "unavailable", value?, format? }
//
//  VisionKit's DataScannerViewController (iOS 16+, an A12 chip or later),
//  in a sheet with a Cancel button. It needs the camera, so the app's
//  Info.plist needs NSCameraUsageDescription; the system asks the first
//  time. "unavailable" on older systems and devices, "denied" when the
//  camera is off for the app.
//
//  UPC-A reads as EAN-13 with a leading 0, as it does everywhere on iOS.
//

import AVFoundation
import HotwireNative
import UIKit
import Vision
import VisionKit

public final class ScanComponent: BridgeComponent {
    override public nonisolated class var name: String { "scan" }

    /// The scanner's delegate, kept alive while the sheet is up.
    private var session: NSObject?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "scan":
            let request: Scan.Request = message.data() ?? Scan.Request(formats: [])
            Task { await scan(request, for: message) }
        default:
            logger.warning("Unknown scan event: \(message.event)")
        }
    }

    private func scan(_ request: Scan.Request, for message: Message) async {
        guard session == nil else { return }
        guard #available(iOS 16.0, *), DataScannerViewController.isSupported else {
            return answer(message, Scan.Reply(status: "unavailable"))
        }
        guard await Camera.access() else { return answer(message, Scan.Reply(status: "denied")) }
        guard DataScannerViewController.isAvailable, let presenter = viewController.map(Confirm.topmost) else {
            return answer(message, Scan.Reply(status: "unavailable"))
        }

        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: Scan.symbologies(for: request.formats))],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        let session = Scan.Session { [weak self] reply in
            self?.session = nil
            self?.answer(message, reply)
        }
        scanner.delegate = session
        self.session = session

        let sheet = UINavigationController(rootViewController: scanner)
        sheet.presentationController?.delegate = session
        scanner.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .cancel,
            primaryAction: UIAction { [weak session, weak sheet] _ in
                sheet?.dismiss(animated: true)
                session?.finish(Scan.Reply(status: "cancelled"))
            }
        )
        presenter.present(sheet, animated: true) {
            do {
                try scanner.startScanning()
            } catch {
                logger.warning("scan: the camera didn't start: \(error.localizedDescription)")
                sheet.dismiss(animated: true)
                session.finish(Scan.Reply(status: "unavailable"))
            }
        }
    }

    private func answer(_ message: Message, _ answer: Scan.Reply) {
        reply(with: message.replacing(data: answer))
    }
}

/// The camera permission, shared by scan and document-scan.
@MainActor
enum Camera {
    /// Whether the app may use the camera, asking the first time.
    static func access() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }
}

/// The VisionKit pieces, apart from the component so they can be tested alone.
@MainActor
enum Scan {
    struct Request: Decodable {
        let formats: [String]

        init(formats: [String]) { self.formats = formats }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            formats = try container.decodeIfPresent([String].self, forKey: .formats) ?? []
        }

        private enum CodingKeys: String, CodingKey { case formats }
    }

    struct Reply: Encodable, Equatable {
        var status: String
        var value: String?
        var format: String?
    }

    /// Each format's Vision symbologies: the first is the one it is named for.
    static let formats: [(name: String, symbologies: [VNBarcodeSymbology])] = [
        ("qr", [.qr, .microQR]),
        ("aztec", [.aztec]),
        ("datamatrix", [.dataMatrix]),
        ("pdf417", [.pdf417, .microPDF417]),
        ("ean13", [.ean13]),
        ("ean8", [.ean8]),
        ("upce", [.upce]),
        ("code128", [.code128]),
        ("code39", [.code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum]),
        ("code93", [.code93, .code93i]),
        ("codabar", [.codabar]),
        ("itf", [.itf14, .i2of5, .i2of5Checksum])
    ]

    /// What to read for the formats asked for; every one for none.
    static func symbologies(for names: [String]) -> [VNBarcodeSymbology] {
        let wanted = formats.filter { names.isEmpty || names.contains($0.name) }
        return wanted.flatMap(\.symbologies)
    }

    /// The format's name in the messages, nil for one bridgekit doesn't name.
    static func format(of symbology: VNBarcodeSymbology) -> String? {
        formats.first { $0.symbologies.contains(symbology) }?.name
    }

    /// The sheet's delegate: the first barcode with text ends it.
    @MainActor
    final class Session: NSObject, UIAdaptivePresentationControllerDelegate {
        private var onFinish: ((Reply) -> Void)?

        init(onFinish: @escaping (Reply) -> Void) {
            self.onFinish = onFinish
        }

        /// Answers once; whatever arrives after the first answer is dropped.
        func finish(_ reply: Reply) {
            guard let onFinish else { return }
            self.onFinish = nil
            onFinish(reply)
        }

        // Swiped down.
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            finish(Reply(status: "cancelled"))
        }
    }
}

@available(iOS 16.0, *)
extension Scan.Session: @preconcurrency DataScannerViewControllerDelegate {
    func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        read(addedItems, in: scanner)
    }

    func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) {
        read([item], in: scanner)
    }

    private func read(_ items: [RecognizedItem], in scanner: DataScannerViewController) {
        for case let .barcode(barcode) in items {
            guard let value = barcode.payloadStringValue, !value.isEmpty else { continue }
            scanner.stopScanning()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            scanner.dismiss(animated: true)
            finish(Scan.Reply(status: "scanned", value: value, format: Scan.format(of: barcode.observation.symbology)))
            return
        }
    }
}
