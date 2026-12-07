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
    completion: @escaping ([String: Any]?, FlutterError?) -> Void
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      guard let image = UIImage(contentsOfFile: path) else {
        DispatchQueue.main.async {
          completion(
            nil,
            FlutterError(code: "no_image", message: "Cannot load image", details: path)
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
      if let selected = mapping[language], !supported.contains(selected) {
        DispatchQueue.main.async { completion(nil, FlutterError(code: "UNSUPPORTED_LANGUAGE", message: "当前系统暂不支持所选语言的图片识别，可粘贴文字翻译。", details: language)) }
        return
      }
      request.recognitionLanguages = (mapping[language].map { [$0] } ?? ["en-US", "zh-Hans", "ja-JP", "ko-KR", "fr-FR", "de-DE", "es-ES", "pt-BR", "it-IT"]).filter { supported.contains($0) }
      if #available(iOS 16.0, *) { request.automaticallyDetectsLanguage = language == "auto" }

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
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: path)
      guard let doc = PDFDocument(url: url) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "invalid_pdf", message: "Cannot open PDF", details: path))
        }
        return
      }
      var pages: [String] = []
      pages.reserveCapacity(doc.pageCount)
      for idx in 0..<doc.pageCount {
        let pageText = doc.page(at: idx)?.string ?? ""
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
    let url = URL(fileURLWithPath: path)
    guard let doc = PDFDocument(url: url) else {
      result(FlutterError(code: "invalid_pdf", message: "Cannot open PDF", details: path))
      return
    }
    result(doc.pageCount)
  }

  private func renderPagePng(
    atPath path: String,
    pageIndex: Int,
    targetWidth: CGFloat,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: path)
      guard
        let doc = PDFDocument(url: url),
        pageIndex >= 0,
        pageIndex < doc.pageCount,
        let page = doc.page(at: pageIndex)
      else {
        DispatchQueue.main.async {
          result(FlutterError(code: "invalid_page", message: "Cannot render PDF page", details: nil))
        }
        return
      }

      let bounds = page.bounds(for: .mediaBox)
      let scale = max(1.0, targetWidth / max(1.0, bounds.width))
      let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)

      let renderer = UIGraphicsImageRenderer(size: size)
      let img = renderer.image { ctx in
        UIColor.white.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.cgContext.saveGState()
        ctx.cgContext.translateBy(x: 0, y: size.height)
        ctx.cgContext.scaleBy(x: scale, y: -scale)
        page.draw(with: .mediaBox, to: ctx.cgContext)
        ctx.cgContext.restoreGState()
      }

      guard let pngData = img.pngData() else {
        DispatchQueue.main.async {
          result(FlutterError(code: "encode_failed", message: "PNG encoding failed", details: nil))
        }
        return
      }
      DispatchQueue.main.async {
        result(FlutterStandardTypedData(bytes: pngData))
      }
    }
  }

  private func getDocumentPageSizes(atPath path: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: path)
      guard let doc = PDFDocument(url: url) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "invalid_pdf", message: "Cannot open PDF", details: path))
        }
        return
      }
      var sizes: [[String: Double]] = []
      sizes.reserveCapacity(doc.pageCount)
      for idx in 0..<doc.pageCount {
        let bounds = doc.page(at: idx)?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 595, height: 842)
        sizes.append([
          "width": Double(max(1.0, bounds.width)),
          "height": Double(max(1.0, bounds.height)),
        ])
      }
      DispatchQueue.main.async {
        result(sizes)
      }
    }
  }

  private static func scopedWordPattern(for language: String) -> String {
    switch language {
    case "en":
      return "[A-Za-z0-9][A-Za-z0-9'\\-]*"
    case "eu":
      return "[A-Za-z0-9\\u00C0-\\u00D6\\u00D8-\\u00F6\\u00F8-\\u024F][A-Za-z0-9\\u00C0-\\u00D6\\u00D8-\\u00F6\\u00F8-\\u024F'\\-]*"
    case "ja":
      return "[\\u3040-\\u30FF\\u3400-\\u4DBF\\u4E00-\\u9FFF\\u3005]|[A-Za-z0-9][A-Za-z0-9'\\-]*"
    case "zh":
      return "[\\u3400-\\u4DBF\\u4E00-\\u9FFF]|[A-Za-z0-9][A-Za-z0-9'\\-]*"
    default:
      return "[A-Za-z0-9\\u00C0-\\u00D6\\u00D8-\\u00F6\\u00F8-\\u024F\\u0400-\\u04FF\\u0600-\\u06FF\\uAC00-\\uD7AF][A-Za-z0-9\\u00C0-\\u00D6\\u00D8-\\u00F6\\u00F8-\\u024F\\u0400-\\u04FF\\u0600-\\u06FF\\uAC00-\\uD7AF'\\-]*"
    }
  }

  private func extractPageWords(atPath path: String, pageIndex: Int, language: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: path)
      guard
        let doc = PDFDocument(url: url),
        pageIndex >= 0,
        pageIndex < doc.pageCount,
        let page = doc.page(at: pageIndex)
      else {
        DispatchQueue.main.async {
          result(["pageText": "", "words": []])
        }
        return
      }
      let mediaBox = page.bounds(for: .mediaBox)
      let pw = max(1.0, mediaBox.width)
      let ph = max(1.0, mediaBox.height)
      let fullText = page.string ?? ""
      let nsText = fullText as NSString
      let regex = try? NSRegularExpression(pattern: Self.scopedWordPattern(for: language), options: [])
      let matches = regex?.matches(in: fullText, options: [], range: NSRange(location: 0, length: nsText.length)) ?? []
      let leadChars = CharacterSet(charactersIn: "([{\"“‘'「『（《【")
      let trailChars = CharacterSet(charactersIn: ",.;:!?)]\"”’'」』）》】、，。；：！？")

      var rawBoxes: [(surface: String, x: Double, y: Double, w: Double, h: Double, lead: String, trail: String)] = []
      for m in matches {
        let word = nsText.substring(with: m.range)
        guard let sel = page.selection(for: m.range) else { continue }
        let b = sel.bounds(for: page)
        if b.isNull || b.isEmpty || b.width <= 0 || b.height <= 0 { continue }
        var lead = ""
        if m.range.location > 0 {
          let prevScalar = nsText.substring(with: NSRange(location: m.range.location - 1, length: 1))
          if prevScalar.unicodeScalars.allSatisfy({ leadChars.contains($0) }) {
            lead = prevScalar
          }
        }
        var trail = ""
        let afterIdx = m.range.location + m.range.length
        if afterIdx < nsText.length {
          let nextScalar = nsText.substring(with: NSRange(location: afterIdx, length: 1))
          if nextScalar.unicodeScalars.allSatisfy({ trailChars.contains($0) }) {
            trail = nextScalar
          }
        }
        let nx = Double((b.minX - mediaBox.minX) / pw)
        let ny = Double(1.0 - ((b.maxY - mediaBox.minY) / ph))
        let nw = Double(b.width / pw)
        let nh = Double(b.height / ph)
        rawBoxes.append((
          surface: word,
          x: min(max(nx, 0.0), 1.0),
          y: min(max(ny, 0.0), 1.0),
          w: min(max(nw, 0.004), 1.0),
          h: min(max(nh, 0.006), 0.25),
          lead: lead,
          trail: trail
        ))
      }

      var wordsOut: [[String: Any]] = []
      wordsOut.reserveCapacity(rawBoxes.count)
      var currentLineIdx = 0
      for i in 0..<rawBoxes.count {
        let cur = rawBoxes[i]
        if i > 0 {
          let prev = rawBoxes[i - 1]
          if abs(cur.y - prev.y) > max(cur.h, prev.h) * 0.55 || cur.x + 0.02 < prev.x {
            currentLineIdx += 1
          }
        }
        var nearestAbove = 0.0
        for j in 0..<rawBoxes.count where i != j {
          let other = rawBoxes[j]
          let oBottom = other.y + other.h
          if oBottom <= cur.y + cur.h * 0.22 {
            let overlap = min(cur.x + cur.w, other.x + other.w) - max(cur.x, other.x)
            if overlap > -0.02 && oBottom > nearestAbove {
              nearestAbove = oBottom
            }
          }
        }
        wordsOut.append([
          "surface": cur.surface,
          "x": cur.x,
          "y": cur.y,
          "w": cur.w,
          "h": cur.h,
          "clearanceAbove": max(0.0, cur.y - nearestAbove),
          "lineIndex": currentLineIdx,
          "leadingPunct": cur.lead,
          "trailingPunct": cur.trail,
        ])
      }

      DispatchQueue.main.async {
        result([
          // V2.6 P0-5d (R12): Let Dart reconstruct pageText in XY-Cut reading order so multi-column PDFKit strings never interleave
          "pageText": "",
          "words": wordsOut,
        ])
      }
    }
  }
}
