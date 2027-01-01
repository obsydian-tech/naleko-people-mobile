import Flutter
import PDFKit
import UIKit

/// Draws a PDF that HR is checking, in memory only (NH-566). The bytes come
/// from Dart, pages go back as pictures, and nothing is written to the phone.
/// There is no Share, Save or "Open in" anywhere on this path. Swift does no
/// choosing: it answers what Dart asks.
final class PdfPreviewBridge {
  static let shared = PdfPreviewBridge()

  private let queue = DispatchQueue(label: "com.naleko.peopleMobile.pdf")
  private var document: PDFDocument?
  private let mostPages = 20

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.naleko.peopleMobile/pdf", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "open":
      guard let typed = call.arguments as? FlutterStandardTypedData else {
        result(nil)
        return
      }
      let data = typed.data
      queue.async {
        // A new document lets go of the one before.
        self.document = nil
        // Password protected, broken or empty: nothing is shown.
        guard let doc = PDFDocument(data: data), !doc.isLocked, doc.pageCount > 0 else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        self.document = doc
        let count = min(doc.pageCount, self.mostPages)
        DispatchQueue.main.async { result(count) }
      }
    case "page":
      guard let args = call.arguments as? [String: Any],
        let index = args["index"] as? Int,
        let width = args["width"] as? Int
      else {
        result(nil)
        return
      }
      queue.async {
        let png = self.render(index: index, width: CGFloat(min(max(width, 200), 1600)))
        DispatchQueue.main.async {
          if let png = png {
            result(FlutterStandardTypedData(bytes: png))
          } else {
            result(nil)
          }
        }
      }
    case "close":
      queue.async {
        self.document = nil
        DispatchQueue.main.async { result(nil) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// One page on white, as a PNG. The height is capped so a very tall page
  /// cannot use up the phone's memory.
  private func render(index: Int, width: CGFloat) -> Data? {
    guard let doc = document, index >= 0, index < min(doc.pageCount, mostPages),
      let page = doc.page(at: index)
    else { return nil }
    let box = page.bounds(for: .cropBox)
    // A turned page swaps its sides.
    let turned = page.rotation % 180 != 0
    let pageWidth = turned ? box.height : box.width
    let pageHeight = turned ? box.width : box.height
    guard pageWidth > 1, pageHeight > 1 else { return nil }
    var scale = width / pageWidth
    let tallest: CGFloat = 3600
    if pageHeight * scale > tallest { scale = tallest / pageHeight }
    let size = CGSize(width: pageWidth * scale, height: pageHeight * scale)
    guard let cgPage = page.pageRef else { return nil }
    // One pixel per point, whatever the phone's screen: the size asked for is
    // the size made.
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let image = renderer.image { context in
      let drawing = context.cgContext
      UIColor.white.setFill()
      drawing.fill(CGRect(origin: .zero, size: size))
      // PDF pages are drawn upside down, and may be turned or cropped: the
      // drawing transform takes care of both.
      drawing.translateBy(x: 0, y: size.height)
      drawing.scaleBy(x: 1, y: -1)
      drawing.concatenate(
        cgPage.getDrawingTransform(
          .cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0,
          preserveAspectRatio: true))
      drawing.drawPDFPage(cgPage)
    }
    return image.pngData()
  }
}
