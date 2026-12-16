import CoreText
import PDFKit
import UIKit
import XCTest

@testable import Runner

/// Verifies iOS PDFKit word extraction matches the Android
/// `PdfPageLayoutExtractor` contract (ligatures, line-end hyphen, curly
/// apostrophes, punctuation) and that word boxes land on rendered ink for
/// rotated / cropped pages.
final class PdfWordGrouperTests: XCTestCase {
  private func makePdf(rotation: Int, crop: Bool) throws -> PDFPage {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("pdfgroup_\(rotation)_\(crop).pdf")
    var media = CGRect(x: 0, y: 0, width: 612, height: 792)
    let ctx = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &media, nil))
    ctx.beginPDFPage(nil)
    let w: CGFloat = 612, h: CGFloat = 792
    let toDisplay: CGAffineTransform
    switch rotation {
    case 90: toDisplay = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
    case 180: toDisplay = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
    case 270: toDisplay = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
    default: toDisplay = .identity
    }
    ctx.concatenate(toDisplay.inverted())
    let font = CTFontCreateWithName("Times-Roman" as CFString, 14, nil)
    var y: CGFloat = ((rotation == 90 || rotation == 270) ? w : h) - 92
    for line in [
      "The signiﬁcant results don’t change; we see compre-",
      "hension improve (markedly). He said “end.”",
    ] {
      let attr = NSAttributedString(string: line, attributes: [.font: font])
      ctx.textPosition = CGPoint(x: 72, y: y)
      CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
      y -= 24
    }
    ctx.endPDFPage()
    ctx.closePDF()
    let doc = try XCTUnwrap(PDFDocument(url: url))
    let page = try XCTUnwrap(doc.page(at: 0))
    page.rotation = rotation
    if crop { page.setBounds(CGRect(x: 36, y: 36, width: 540, height: 720), for: .cropBox) }
    XCTAssertTrue(doc.write(to: url))
    return try XCTUnwrap(PDFDocument(url: url)?.page(at: 0))
  }

  func testGroupingFollowsAndroidRules() {
    let text = "The signi\u{FB01}cant don\u{2019}t compre-\nhension (markedly). “end.”"
    let words = PdfWordGrouper.group(text: text, language: "en") { _ in CGRect(x: 0.1, y: 0.1, width: 0.05, height: 0.02) }
    let tokens = words.map { "\($0.leadingPunct)\($0.surface)\($0.trailingPunct)" }
    XCTAssertEqual(tokens, ["The", "significant", "don't", "compre-", "hension", "(markedly).", "“end.”"])
    XCTAssertEqual(words.first(where: { $0.surface == "compre" })?.trailingPunct, "-")
  }

  func testCjkCharactersAreSingleWords() {
    let words = PdfWordGrouper.group(text: "语渡reader", language: "zh") { _ in CGRect(x: 0, y: 0, width: 0.1, height: 0.02) }
    XCTAssertEqual(words.map(\.surface), ["语", "渡", "reader"])
  }

  func testWordBoxesLandOnInkForRotatedAndCroppedPages() throws {
    for (rotation, crop) in [(0, false), (0, true), (90, false), (180, false), (270, false)] {
      let page = try makePdf(rotation: rotation, crop: crop)
      let words = PdfPageGeometry.extractWords(page: page, language: "en")
      let surfaces = words.compactMap { $0["surface"] as? String }
      for expected in ["significant", "don't", "compre", "hension", "markedly", "end"] {
        XCTAssertTrue(surfaces.contains(expected), "rot=\(rotation) missing \(expected): \(surfaces)")
      }
      let image = try XCTUnwrap(PdfPageGeometry.render(page: page, targetWidth: 1000))
      let size = PdfPageGeometry.displaySize(page)
      XCTAssertEqual(Double(image.width) / Double(image.height), Double(size.width / size.height), accuracy: 0.01)
      for word in words {
        let rect = CGRect(
          x: word["x"] as? Double ?? 0, y: word["y"] as? Double ?? 0,
          width: word["w"] as? Double ?? 0, height: word["h"] as? Double ?? 0)
        XCTAssertGreaterThan(inkRatio(image, rect), 0.02, "rot=\(rotation) no ink under \(word["surface"] ?? "")")
      }
    }
  }

  func testWatermarksAreSuppressedWhilePreservingTitlesLinksAndBody() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("pdf_watermark_suppression.pdf")
    var media = CGRect(x: 0, y: 0, width: 612, height: 792)
    let ctx = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &media, nil))
    ctx.beginPDFPage(nil)

    let titleFont = CTFontCreateWithName("Times-Bold" as CFString, 26, nil)
    ctx.textPosition = CGPoint(x: 72, y: 730)
    CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(
      string: "Scaling Transformer Models",
      attributes: [.font: titleFont, .foregroundColor: CGColor(gray: 0.05, alpha: 1.0)]
    )), ctx)

    let bodyFont = CTFontCreateWithName("Times-Roman" as CFString, 12, nil)
    for idx in 0..<5 {
      ctx.textPosition = CGPoint(x: 72, y: CGFloat(680 - idx * 24))
      CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(
        string: "Normal academic sentence \(idx) discussing attention.",
        attributes: [.font: bodyFont, .foregroundColor: CGColor(gray: 0.05, alpha: 1.0)]
      )), ctx)
    }

    ctx.saveGState()
    ctx.translateBy(x: 130, y: 500)
    ctx.rotate(by: 35.0 * .pi / 180.0)
    let wmFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 48, nil)
    ctx.textPosition = .zero
    CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(
      string: "CONFIDENTIAL 仅供学习",
      attributes: [.font: wmFont, .foregroundColor: CGColor(gray: 0.80, alpha: 0.35)]
    )), ctx)
    ctx.restoreGState()

    ctx.saveGState()
    ctx.translateBy(x: 34, y: 300)
    ctx.rotate(by: .pi / 2.0)
    ctx.textPosition = .zero
    CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(
      string: "STAMP2026MARGIN",
      attributes: [.font: bodyFont, .foregroundColor: CGColor(gray: 0.30, alpha: 1.0)]
    )), ctx)
    ctx.restoreGState()

    ctx.endPDFPage()
    ctx.closePDF()

    let page = try XCTUnwrap(PDFDocument(url: url)?.page(at: 0))
    let surfaces = Set(PdfPageGeometry.extractWords(page: page, language: "zh").compactMap { $0["surface"] as? String })
    for expected in ["Scaling", "Transformer", "Models", "Normal", "academic", "attention"] {
      XCTAssertTrue(surfaces.contains(expected), "Missing body word \(expected)")
    }
    for watermark in ["CONFIDENTIAL", "仅", "供", "学", "习", "STAMP2026MARGIN"] {
      XCTAssertFalse(surfaces.contains(watermark), "Leaked watermark \(watermark)")
    }
    let cleanedText = PdfPageGeometry.cleanPageText(page: page)
    XCTAssertFalse(cleanedText.contains("CONFIDENTIAL"))
    XCTAssertTrue(cleanedText.contains("Scaling Transformer Models"))
  }

  private func inkRatio(_ img: CGImage, _ r: CGRect) -> Double {
    guard let data = img.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return 0 }
    let w = img.width, h = img.height, bpr = img.bytesPerRow, bpp = img.bitsPerPixel / 8
    let x0 = max(0, Int(r.minX * Double(w))), x1 = min(w - 1, Int(r.maxX * Double(w)))
    let y0 = max(0, Int(r.minY * Double(h))), y1 = min(h - 1, Int(r.maxY * Double(h)))
    guard x1 > x0, y1 > y0 else { return 0 }
    var dark = 0, total = 0
    for yy in y0...y1 {
      for xx in x0...x1 {
        let o = yy * bpr + xx * bpp
        if Int(p[o]) + Int(p[o + 1]) + Int(p[o + 2]) < 300 { dark += 1 }
        total += 1
      }
    }
    return Double(dark) / Double(total)
  }
}
