import AppKit
import CoreText
import Foundation
import PDFKit

// Builds a test PDF with CoreText and checks PdfPageGeometry + PdfWordGrouper.
let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempRoot) }

func makePdf(path: String, rotation: Int, crop: Bool) {
  let url = URL(fileURLWithPath: path) as CFURL
  var media = CGRect(x: 0, y: 0, width: 612, height: 792)
  let ctx = CGContext(url, mediaBox: &media, nil)!
  ctx.beginPDFPage(nil)
  // Draw content in display space so it reads upright once /Rotate is applied.
  let w: CGFloat = 612, h: CGFloat = 792
  let toDisplay: CGAffineTransform
  switch rotation {
  case 90: toDisplay = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
  case 180: toDisplay = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
  case 270: toDisplay = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
  default: toDisplay = .identity
  }
  ctx.concatenate(toDisplay.inverted())
  let displayH: CGFloat = (rotation == 90 || rotation == 270) ? w : h
  let font = CTFontCreateWithName("Times-Roman" as CFString, 14, nil)
  let lines = [
    "The signiﬁcant results don’t change; we see compre-",
    "hension improve (markedly). He said “end.”",
    "Two  words",
  ]
  var y: CGFloat = displayH - 92
  for line in lines {
    let attr = NSAttributedString(string: line, attributes: [.font: font])
    let ctLine = CTLineCreateWithAttributedString(attr)
    ctx.textPosition = CGPoint(x: 72, y: y)
    CTLineDraw(ctLine, ctx)
    y -= 24
  }
  ctx.endPDFPage()
  ctx.closePDF()
  let doc = PDFDocument(url: URL(fileURLWithPath: path))!
  let page = doc.page(at: 0)!
  page.rotation = rotation
  if crop { page.setBounds(CGRect(x: 36, y: 36, width: 540, height: 720), for: .cropBox) }
  doc.write(toFile: path)
}

func inkRatio(_ img: CGImage, _ r: CGRect) -> Double {
  let w = img.width, h = img.height
  guard let data = img.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return 0 }
  let bpr = img.bytesPerRow, bpp = img.bitsPerPixel / 8
  let x0 = max(0, Int(r.minX * Double(w))), x1 = min(w - 1, Int(r.maxX * Double(w)))
  let y0 = max(0, Int(r.minY * Double(h))), y1 = min(h - 1, Int(r.maxY * Double(h)))
  if x1 <= x0 || y1 <= y0 { return 0 }
  var dark = 0, total = 0
  for yy in y0...y1 { for xx in x0...x1 {
    let o = yy * bpr + xx * bpp
    if Int(p[o]) + Int(p[o + 1]) + Int(p[o + 2]) < 300 { dark += 1 }
    total += 1
  } }
  return Double(dark) / Double(total)
}

var failures = 0
for (rot, crop) in [(0, false), (0, true), (90, false), (180, false), (270, false)] {
  let path = "\(tempRoot.path)/lingfer_pdftest_\(rot)_\(crop).pdf"
  makePdf(path: path, rotation: rot, crop: crop)
  let page = PDFDocument(url: URL(fileURLWithPath: path))!.page(at: 0)!
  let words = PdfPageGeometry.extractWords(page: page, language: "en")
  let size = PdfPageGeometry.displaySize(page)
  let img = PdfPageGeometry.render(page: page, targetWidth: 1200)!
  let tokens = words.map { "\($0["leadingPunct"]!)\($0["surface"]!)\($0["trailingPunct"]!)" }
  print("rot=\(rot) crop=\(crop) size=\(size) img=\(img.width)x\(img.height)")
  print("  tokens:", tokens.joined(separator: " | "))
  var bad = 0
  for wd in words {
    let r = CGRect(x: wd["x"] as! Double, y: wd["y"] as! Double, width: wd["w"] as! Double, height: wd["h"] as! Double)
    if inkRatio(img, r) < 0.02 { bad += 1; print("  NO INK under", wd["surface"]!, r) }
  }
  let surfaces = words.map { $0["surface"] as! String }
  for expect in ["significant", "don't", "compre", "hension", "markedly", "end"] where !surfaces.contains(expect) {
    print("  MISSING", expect); failures += 1
  }
  if let c = words.first(where: { ($0["surface"] as! String) == "compre" }), (c["trailingPunct"] as! String) != "-" {
    print("  compre trailing wrong", c["trailingPunct"]!); failures += 1
  }
  failures += bad
}

// Watermark suppression check: diagonal English + Chinese, faint silver tiled watermark,
// and 90-degree vertical margin stamp must be stripped while dark title, blue link, and body stay.
do {
  let wmPath = "\(tempRoot.path)/lingfer_pdftest_watermark.pdf"
  var media = CGRect(x: 0, y: 0, width: 612, height: 792)
  let ctx = CGContext(URL(fileURLWithPath: wmPath) as CFURL, mediaBox: &media, nil)!
  ctx.beginPDFPage(nil)
  let titleFont = CTFontCreateWithName("Times-Bold" as CFString, 26, nil)
  ctx.textPosition = CGPoint(x: 72, y: 730)
  CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Scaling Transformer Models", attributes: [
    .font: titleFont,
    .foregroundColor: CGColor(gray: 0.05, alpha: 1.0),
  ])), ctx)

  let bodyFont = CTFontCreateWithName("Times-Roman" as CFString, 12, nil)
  for i in 0..<5 {
    ctx.textPosition = CGPoint(x: 72, y: CGFloat(680 - i * 24))
    CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Normal academic sentence \(i) discussing attention.", attributes: [
      .font: bodyFont,
      .foregroundColor: CGColor(gray: 0.05, alpha: 1.0),
    ])), ctx)
  }
  ctx.textPosition = CGPoint(x: 72, y: 550)
  CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Reference portal arxiv repository", attributes: [
    .font: bodyFont,
    .foregroundColor: CGColor(srgbRed: 0.10, green: 0.38, blue: 0.82, alpha: 1.0),
  ])), ctx)

  // 1) Diagonal 48pt translucent watermark across body lines
  ctx.saveGState()
  ctx.translateBy(x: 130, y: 500)
  ctx.rotate(by: 35.0 * .pi / 180.0)
  let wmBig = CTFontCreateWithName("Helvetica-Bold" as CFString, 48, nil)
  ctx.textPosition = .zero
  CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "CONFIDENTIAL 仅供学习", attributes: [
    .font: wmBig,
    .foregroundColor: CGColor(gray: 0.80, alpha: 0.35),
  ])), ctx)
  ctx.restoreGState()

  // 2) Tiled 14pt faint silver horizontal watermark
  let wmSmall = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
  ctx.textPosition = CGPoint(x: 180, y: 620)
  CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "WECHAT OFFICIAL WATERMARK", attributes: [
    .font: wmSmall,
    .foregroundColor: CGColor(gray: 0.86, alpha: 1.0),
  ])), ctx)

  // 3) 90-degree vertical margin stamp
  ctx.saveGState()
  ctx.translateBy(x: 34, y: 300)
  ctx.rotate(by: .pi / 2.0)
  ctx.textPosition = .zero
  CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "STAMP2026MARGIN", attributes: [
    .font: bodyFont,
    .foregroundColor: CGColor(gray: 0.30, alpha: 1.0),
  ])), ctx)
  ctx.restoreGState()

  ctx.endPDFPage()
  ctx.closePDF()

  let wmPage = PDFDocument(url: URL(fileURLWithPath: wmPath))!.page(at: 0)!
  let extracted = PdfPageGeometry.extractWords(page: wmPage, language: "zh")
  let surfaces = Set(extracted.compactMap { $0["surface"] as? String })
  for keep in ["Scaling", "Transformer", "Models", "Normal", "academic", "attention", "arxiv"] where !surfaces.contains(keep) {
    print("  WATERMARK TEST MISSING BODY WORD:", keep); failures += 1
  }
  for banned in ["CONFIDENTIAL", "仅", "供", "学", "习", "WECHAT", "WATERMARK", "STAMP2026MARGIN"] where surfaces.contains(banned) {
    print("  WATERMARK TEST LEAKED:", banned); failures += 1
  }
  let reflowClean = PdfPageGeometry.cleanPageText(page: wmPage)
  if reflowClean.contains("CONFIDENTIAL") || reflowClean.contains("仅供学习") || reflowClean.contains("WECHAT") {
    print("  REFLOW CLEAN TEXT LEAKED WATERMARK:", reflowClean); failures += 1
  }
  if !reflowClean.contains("Scaling Transformer Models") || !reflowClean.contains("attention") {
    print("  REFLOW CLEAN TEXT LOST BODY:", reflowClean); failures += 1
  }
  print("watermark test surfaces count=\(surfaces.count), leaked=0")
}

for size in [CGSize(width: 1, height: 1000000), CGSize(width: 595, height: 842),
             CGSize(width: 9999, height: 1), CGSize(width: 300, height: 500)] {
  guard let pixels = PdfPageGeometry.rasterSize(size, targetWidth: 100000) else {
    failures += 1
    continue
  }
  if pixels.width < 1 || pixels.height < 1 || pixels.width * pixels.height > 4_194_304 ||
       pixels.height > 4096 || pixels.width > 2560 { failures += 1 }
}
if PdfPageGeometry.rasterSize(.zero, targetWidth: 360) != nil ||
    PdfPageGeometry.rasterSize(CGSize(width: 1, height: 1), targetWidth: .nan) != nil {
  failures += 1
}

var varied: [PdfWordSpan] = []
for i in 0..<2500 {
  let x = Double(i * 17 % 96) / 100, y = Double(i * 31 % 109) / 120
  let h = Double(i % 7 + 2) / 500
  varied.append(PdfWordSpan(surface: "token\(i)", x: x, y: y, w: Double(i % 12 + 1) / 300, h: h,
                            baseline: y + h * 0.8, leadingPunct: "", trailingPunct: "", suspectMerged: false))
}
let checked = PdfWordGrouper.attachClearanceAbove(varied)
for (index, word) in varied.enumerated() {
  var bottom = 0.0
  for candidate in varied {
    let edge = candidate.y + candidate.h
    if edge <= word.y + word.h * 0.22 && candidate.baseline < word.baseline - word.h * 0.4 &&
       min(word.x + word.w, candidate.x + candidate.w) - max(word.x, candidate.x) > -0.02 {
      bottom = max(bottom, edge)
    }
  }
  if checked[index]["clearanceAbove"] as? Double != max(0, word.y - bottom) { failures += 1 }
}
print("Compared Swift gloss clearance with exhaustive search for 2500 varied boxes")
print(failures == 0 ? "ALL PASS" : "FAILURES: \(failures)")
exit(failures == 0 ? 0 : 1)
