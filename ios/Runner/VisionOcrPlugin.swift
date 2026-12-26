import PDFKit
import Flutter
import ImageIO
import NaturalLanguage
import UIKit
import Vision

/// iOS OCR implementation based on Apple Vision.
///
/// This avoids CocoaPods downloading MLKit language models from `dl.google.com`,
/// which may fail on some networks. It also exposes per-line layout data so the
/// Flutter scan reader can place a transparent selectable text layer over the
/// original image.
public final class VisionOcrPlugin: NSObject, FlutterPlugin {
  private static let channelName = "lingfer/vision_ocr"

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = VisionOcrPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "recognizeText":
      guard
        let args = call.arguments as? [String: Any],
        let path = args["path"] as? String,
        !path.isEmpty
      else {
        result(FlutterError(code: "bad_args", message: "Missing image path", details: nil))
        return
      }
      recognizeText(atPath: path, language: args["language"] as? String ?? args["script"] as? String ?? "auto", result: result)
    case "recognizeTextLayout":
      guard
        let args = call.arguments as? [String: Any],
        let path = args["path"] as? String,
        !path.isEmpty
      else {
        result(FlutterError(code: "bad_args", message: "Missing image path", details: nil))
        return
      }
      recognizeTextLayout(atPath: path, language: args["language"] as? String ?? args["script"] as? String ?? "auto", result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func recognizeText(atPath path: String, language: String, result: @escaping FlutterResult) {
    performRecognition(atPath: path, language: language) { payload, error in
      if let error {
        result(error)
      } else if let payload {
        let lines = payload["lines"] as? [[String: Any]] ?? []
        let text = lines
          .compactMap { $0["text"] as? String }
          .joined(separator: "\n")
        result(text)
      }
    }
  }

  private func recognizeTextLayout(atPath path: String, language: String, result: @escaping FlutterResult) {
    performRecognition(atPath: path, language: language) { payload, error in
      if let error {
        result(error)
      } else if let payload {
        result(payload)
      }
    }
  }

  private func performRecognition(
    atPath path: String,
    language: String,
    completion deliver: @escaping ([String: Any]?, FlutterError?) -> Void
  ) {
    // Vision may invoke the handler as well as throw from perform(). Both
    // failure paths arrive on the main queue, but the channel can reply once.
    var finished = false
    let completion: ([String: Any]?, FlutterError?) -> Void = { value, error in
      guard !finished else { return }
      finished = true
      deliver(value, error)
    }
    DispatchQueue.global(qos: .userInitiated).async {
      guard let image = UIImage(contentsOfFile: path) else {
        DispatchQueue.main.async {
          completion(
            nil,
            FlutterError(code: "no_image", message: "Cannot load image", details: nil)
          )
        }
        return
      }
      guard let cgImage = image.cgImage else {
        DispatchQueue.main.async {
          completion(
            nil,
            FlutterError(code: "no_cgimage", message: "Unsupported image", details: nil)
          )
        }
        return
      }

      let rotated = [.left, .right, .leftMirrored, .rightMirrored].contains(image.imageOrientation)
      let imageWidth = CGFloat(rotated ? cgImage.height : cgImage.width)
      let imageHeight = CGFloat(rotated ? cgImage.width : cgImage.height)
      let orientation = Self.cgImageOrientation(for: image.imageOrientation)

      let request = VNRecognizeTextRequest { request, error in
        if let error = error {
          DispatchQueue.main.async {
            completion(
              nil,
              FlutterError(
                code: "vision_error",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
          return
        }

        let observations = request.results as? [VNRecognizedTextObservation] ?? []
        var linesPayload: [[String: Any]] = []
        linesPayload.reserveCapacity(observations.count)

        for observation in observations {
          guard let candidate = observation.topCandidates(1).first, !candidate.string.isEmpty else { continue }
          let box = observation.boundingBox
          let value = candidate.string
          let tokenizer = NLTokenizer(unit: .word)
          tokenizer.string = value
          var words: [[String: Any]] = []
          tokenizer.enumerateTokens(in: value.startIndex..<value.endIndex) { range, _ in
            if let tokenBox = try? candidate.boundingBox(for: range)?.boundingBox {
              words.append([
                "text": String(value[range]), "start": NSRange(range, in: value).location,
                "end": NSMaxRange(NSRange(range, in: value)),
                "left": tokenBox.minX * imageWidth, "top": (1-tokenBox.maxY) * imageHeight,
                "width": tokenBox.width * imageWidth, "height": tokenBox.height * imageHeight
              ])
            }
            return true
          }
          linesPayload.append([
            "id": "s\(linesPayload.count)", "text": value,
            "left": box.minX * imageWidth, "top": (1-box.maxY) * imageHeight,
            "width": box.width * imageWidth, "height": box.height * imageHeight, "words": words
          ])
        }
        let wholeText = linesPayload.compactMap { $0["text"] as? String }.joined(separator: "\n")
        let identifier = NLLanguageRecognizer()
        identifier.processString(wholeText)
        let detected = identifier.dominantLanguage?.rawValue.components(separatedBy: "-").first ?? "en"

        let payload: [String: Any] = [
          "text": linesPayload
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n"),
          "imageWidth": Double(imageWidth),
          "imageHeight": Double(imageHeight),
          "detectedLanguage": detected,
          "lines": linesPayload,
        ]

        DispatchQueue.main.async {
          completion(payload, nil)
        }
      }

      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      let mapping = ["en":"en-US", "latin":"en-US", "zh":"zh-Hans", "chinese":"zh-Hans", "ja":"ja-JP", "japanese":"ja-JP", "ko":"ko-KR", "korean":"ko-KR", "fr":"fr-FR", "de":"de-DE", "es":"es-ES", "pt":"pt-BR", "it":"it-IT", "hi":"hi-IN", "devanagari":"hi-IN"]
      let supported = (try? request.supportedRecognitionLanguages()) ?? ["en-US", "zh-Hans"]
      let desired: [String]
      if language == "eu" {
        desired = ["fr-FR", "de-DE", "es-ES", "en-US"]
      } else if let selected = mapping[language] {
        desired = [selected]
      } else {
        desired = ["en-US", "zh-Hans", "ja-JP", "ko-KR", "fr-FR", "de-DE", "es-ES", "pt-BR", "it-IT"]
      }
      let available = desired.filter { supported.contains($0) }
      guard !available.isEmpty else {
        DispatchQueue.main.async {
          completion(nil, FlutterError(code: "UNSUPPORTED_LANGUAGE",
            message: "当前系统暂不支持所选语言的图片识别。", details: nil))
        }
        return
      }
      request.recognitionLanguages = available
      if #available(iOS 16.0, *) {
        request.automaticallyDetectsLanguage = language == "auto" || language == "eu"
      }

      let handler = VNImageRequestHandler(
        cgImage: cgImage,
        orientation: orientation,
        options: [:]
      )
      do {
        try handler.perform([request])
      } catch {
        DispatchQueue.main.async {
          completion(
            nil,
            FlutterError(
              code: "perform_error",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      }
    }
  }

  private static func cgImageOrientation(for orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
    switch orientation {
    case .up:
      return .up
    case .down:
      return .down
    case .left:
      return .left
    case .right:
      return .right
    case .upMirrored:
      return .upMirrored
    case .downMirrored:
      return .downMirrored
    case .leftMirrored:
      return .leftMirrored
    case .rightMirrored:
      return .rightMirrored
    @unknown default:
      return .up
    }
  }
}

/// Native iOS PDF text extraction and page rendering using Apple PDFKit (`T4.1`).
/// Zero external binary dependencies and zero commercial licensing restrictions.
public final class PdfKitPlugin: NSObject, FlutterPlugin {
  private static let channelName = "lingfer/pdf_kit"
  private let work: OperationQueue = {
    let queue = OperationQueue()
    queue.qualityOfService = .userInitiated
    queue.maxConcurrentOperationCount = 2
    return queue
  }()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = PdfKitPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard
      let args = call.arguments as? [String: Any],
      let path = args["path"] as? String,
      !path.isEmpty
    else {
      result(FlutterError(code: "bad_args", message: "Missing PDF path", details: nil))
      return
    }

    switch call.method {
    case "extractPagesText":
      extractPagesText(atPath: path, result: result)
    case "getPageCount":
      getPageCount(atPath: path, result: result)
    case "getDocumentPageSizes":
      getDocumentPageSizes(atPath: path, result: result)
    case "extractPageWords":
      let pageIndex = args["pageIndex"] as? Int ?? 0
      let language = args["language"] as? String ?? "en"
      extractPageWords(atPath: path, pageIndex: pageIndex, language: language, result: result)
    case "renderPagePng":
      let pageIndex = args["pageIndex"] as? Int ?? 0
      let width = args["width"] as? Double ?? 1080.0
      renderPagePng(atPath: path, pageIndex: pageIndex, targetWidth: CGFloat(width), result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func extractPagesText(atPath path: String, result: @escaping FlutterResult) {
    work.addOperation {
      let url = URL(fileURLWithPath: path)
      guard let doc = PDFDocument(url: url), !doc.isLocked, doc.pageCount > 0 else {
        DispatchQueue.main.async {
          result(FlutterError(code: "invalid_pdf", message: "Cannot open PDF", details: nil))
        }
        return
      }
      var pages: [String] = []
      pages.reserveCapacity(doc.pageCount)
      for idx in 0..<doc.pageCount {
        let pageText = autoreleasepool {
          doc.page(at: idx).map(PdfPageGeometry.cleanPageText) ?? ""
        }
        pages.append(pageText)
      }
      let title = (doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String) ?? ""
      let author = (doc.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String) ?? ""
      DispatchQueue.main.async {
        result([
          "title": title,
          "author": author,
          "pages": pages,
        ])
      }
    }
  }

  private func getPageCount(atPath path: String, result: @escaping FlutterResult) {
    work.addOperation {
      let doc = PDFDocument(url: URL(fileURLWithPath: path))
      let count = doc?.isLocked == false ? doc?.pageCount : nil
      DispatchQueue.main.async {
        if let count {
          result(count)
        } else {
          result(FlutterError(code: "invalid_pdf", message: "Cannot open PDF", details: nil))
        }
      }
    }
  }

  /// Renders the displayed page (crop box + `/Rotate`), mirroring Android `PdfRenderer`.
  private func renderPagePng(
    atPath path: String,
    pageIndex: Int,
    targetWidth: CGFloat,
    result: @escaping FlutterResult
  ) {
    work.addOperation {
      let url = URL(fileURLWithPath: path)
      guard
        let doc = PDFDocument(url: url), !doc.isLocked,
        pageIndex >= 0,
        pageIndex < doc.pageCount,
        let page = doc.page(at: pageIndex),
        let cg = PdfPageGeometry.render(page: page, targetWidth: targetWidth),
        let pngData = UIImage(cgImage: cg).pngData()
      else {
        DispatchQueue.main.async {
          result(FlutterError(code: "invalid_page", message: "Cannot render PDF page", details: nil))
        }
        return
      }
      DispatchQueue.main.async {
        result(FlutterStandardTypedData(bytes: pngData))
      }
    }
  }

  /// Displayed page sizes in points (crop box, width/height swapped for 90°/270°).
  private func getDocumentPageSizes(atPath path: String, result: @escaping FlutterResult) {
    work.addOperation {
      let url = URL(fileURLWithPath: path)
      guard let doc = PDFDocument(url: url), !doc.isLocked, doc.pageCount > 0 else {
        DispatchQueue.main.async {
          result(FlutterError(code: "invalid_pdf", message: "Cannot open PDF", details: nil))
        }
        return
      }
      var sizes: [[String: Double]] = []
      sizes.reserveCapacity(doc.pageCount)
      for idx in 0..<doc.pageCount {
        let size = autoreleasepool {
          doc.page(at: idx).map(PdfPageGeometry.displaySize) ?? CGSize(width: 595, height: 842)
        }
        sizes.append(["width": Double(size.width), "height": Double(size.height)])
      }
      DispatchQueue.main.async {
        result(sizes)
      }
    }
  }

  /// Word spans with the exact Android `PdfPageLayoutExtractor` contract; ordered
  /// `pageText` is reconstructed in Dart via Recursive XY-Cut.
  private func extractPageWords(atPath path: String, pageIndex: Int, language: String, result: @escaping FlutterResult) {
    work.addOperation {
      let url = URL(fileURLWithPath: path)
      guard
        let doc = PDFDocument(url: url), !doc.isLocked,
        pageIndex >= 0,
        pageIndex < doc.pageCount,
        let page = doc.page(at: pageIndex)
      else {
        DispatchQueue.main.async {
          result(["pageText": "", "words": []])
        }
        return
      }
      let words = PdfPageGeometry.extractWords(page: page, language: language)
      DispatchQueue.main.async {
        result(["pageText": "", "words": words])
      }
    }
  }
}
