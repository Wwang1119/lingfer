import CoreGraphics
import Foundation
import PDFKit

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Display-space geometry for a PDF page: crop box with `/Rotate` applied,
/// matching what Android `PdfRenderer` renders and what PDFBox reports, plus
/// native watermark suppression (rotated/diagonal stamps, translucent/faint-gray
/// watermark ink, and oversized overlapping background stamps).
enum PdfPageGeometry {
  static let box: PDFDisplayBox = .cropBox
  private static let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB)

  static func normalizedRotation(_ page: PDFPage) -> Int {
    return ((page.rotation % 360) + 360) % 360
  }

  /// Displayed page size in PDF points (width/height swapped for 90°/270°).
  static func displaySize(_ page: PDFPage) -> CGSize {
    let b = page.bounds(for: box)
    let r = normalizedRotation(page)
    return (r == 90 || r == 270)
      ? CGSize(width: max(1, b.height), height: max(1, b.width))
      : CGSize(width: max(1, b.width), height: max(1, b.height))
  }

  /// Maps a rect in PDF page space (y-up) to normalized display space
  /// (origin top-left, y-down, 0...1).
  static func normalizedRect(_ rect: CGRect, page: PDFPage) -> CGRect {
    let b = page.bounds(for: box)
    let size = displaySize(page)
    let local = rect.offsetBy(dx: -b.minX, dy: -b.minY)
    let w = b.width, h = b.height
    let out: CGRect
    switch normalizedRotation(page) {
    case 90:
      out = CGRect(x: local.minY, y: w - local.maxX, width: local.height, height: local.width)
    case 180:
      out = CGRect(x: w - local.maxX, y: h - local.maxY, width: local.width, height: local.height)
    case 270:
      out = CGRect(x: h - local.maxY, y: local.minX, width: local.height, height: local.width)
    default:
      out = local
    }
    return CGRect(
      x: out.minX / size.width,
      y: 1.0 - out.maxY / size.height,
      width: out.width / size.width,
      height: out.height / size.height
    )
  }

  private static func selectionRect(for range: NSRange, page: PDFPage) -> CGRect? {
    guard range.length > 0, let sel = page.selection(for: range) else { return nil }
    let b = sel.bounds(for: page)
    if b.isNull || b.isInfinite || b.width <= 0 || b.height <= 0 { return nil }
    return normalizedRect(b, page: page)
  }

  private static func extractCGColor(_ raw: Any?) -> CGColor? {
    guard let raw else { return nil }
    #if canImport(UIKit)
    if let c = raw as? UIColor { return c.cgColor }
    #elseif canImport(AppKit)
    if let c = raw as? NSColor { return c.cgColor }
    #endif
    let ref = raw as AnyObject
    if CFGetTypeID(ref) == CGColor.typeID {
      return (ref as! CGColor)
    }
    return nil
  }

  private static func inkMetrics(
    from attrStr: NSAttributedString?,
    at index: Int
  ) -> (lum: Double, chroma: Double, alpha: Double)? {
    guard let attrStr, index >= 0, index < attrStr.length else { return nil }
    guard let cg = extractCGColor(attrStr.attribute(.foregroundColor, at: index, effectiveRange: nil)),
          let space = srgbSpace,
          let srgb = cg.converted(to: space, intent: .defaultIntent, options: nil),
          let comps = srgb.components, comps.count >= 4 else {
      return nil
    }
    let r = Double(comps[0]), g = Double(comps[1]), b = Double(comps[2]), a = Double(comps[3])
    let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    let chroma = max(r, max(g, b)) - min(r, min(g, b))
    return (lum: lum, chroma: chroma, alpha: a)
  }

  /// Filters rotated/diagonal stamps, translucent or faint silver-gray watermarks,
  /// and oversized background stamps overlapping body words, while preserving
  /// titles, drop caps, colored hyperlinks, and dark/muted footnotes.
  private static func filterWatermarks(
    _ words: [PdfWordSpan],
    page: PDFPage,
    text: String
  ) -> [PdfWordSpan] {
    guard words.count >= 4 else { return words }
    let sortedH = words.map(\.h).sorted()
    let medianH = sortedH[sortedH.count / 2]
    let nsLen = (text as NSString).length
    let attrStr = (page.attributedString?.length == nsLen) ? page.attributedString : nil

    var rotatedFlags = Array(repeating: false, count: words.count)
    var transparentFlags = Array(repeating: false, count: words.count)
    var ultraFaintFlags = Array(repeating: false, count: words.count)
    var mediumFaintFlags = Array(repeating: false, count: words.count)

    for i in words.indices {
      let w = words[i]
      if w.surface.count >= 3, w.firstCharRange != w.lastCharRange,
         let c0 = selectionRect(for: w.firstCharRange, page: page),
         let c1 = selectionRect(for: w.lastCharRange, page: page) {
        let dx = Double(abs(c1.midX - c0.midX))
        let dy = Double(abs(c1.midY - c0.midY))
        let singleH = max(0.006, Double(min(c0.height, c1.height)))
        let maxSingleH = Double(max(c0.height, c1.height))
        let isDiagonal = dy > singleH * 0.85 && dy > dx * 0.22 && w.h > maxSingleH * 1.40
        let isVertical = w.surface.count >= 4 && dy > singleH * 1.8 && dy > dx * 2.0
        rotatedFlags[i] = isDiagonal || isVertical
      }
      if let ink = inkMetrics(from: attrStr, at: w.range.location) {
        if ink.alpha > 0.0 && ink.alpha < 0.55 {
          transparentFlags[i] = true
        } else if ink.alpha >= 0.55 && ink.chroma < 0.10 {
          if ink.lum > 0.78 && ink.lum < 0.97 {
            ultraFaintFlags[i] = true
          } else if ink.lum > 0.68 && ink.lum <= 0.78 {
            mediumFaintFlags[i] = true
          }
        }
      }
    }

    let normalIdxs = words.indices.filter { i in
      !rotatedFlags[i] && !transparentFlags[i] && !ultraFaintFlags[i] && !mediumFaintFlags[i]
        && words[i].h <= medianH * 1.75
    }
    let hasNormalBody = normalIdxs.count >= 3

    func overlapsNormalBody(_ w: PdfWordSpan) -> Bool {
      let ix = w.w * 0.10, iy = w.h * 0.10
      let wx0 = w.x + ix, wy0 = w.y + iy
      let wx1 = w.x + w.w - ix, wy1 = w.y + w.h - iy
      guard wx1 > wx0, wy1 > wy0 else { return false }
      for j in normalIdxs {
        let o = words[j]
        let ox = min(wx1, o.x + o.w) - max(wx0, o.x)
        let oy = min(wy1, o.y + o.h) - max(wy0, o.y)
        if ox > 0, oy > 0, (ox * oy) >= max(0.00001, o.w * o.h) * 0.28 {
          return true
        }
      }
      return false
    }

    var kept: [PdfWordSpan] = []
    kept.reserveCapacity(words.count)
    for i in words.indices {
      let w = words[i]
      if rotatedFlags[i] { continue }
      if hasNormalBody && (transparentFlags[i] || ultraFaintFlags[i]) { continue }
      if hasNormalBody && mediumFaintFlags[i] && (w.h > medianH * 1.65 || overlapsNormalBody(w)) {
        continue
      }
      if w.h > medianH * 2.1 && overlapsNormalBody(w) { continue }
      kept.append(w)
    }
    return kept.isEmpty ? words : kept
  }

  /// Returns page text with translucent / ultra-faint watermark runs stripped for Reflow import.
  static func cleanPageText(page: PDFPage) -> String {
    let raw = page.string ?? ""
    guard !raw.isEmpty, let attr = page.attributedString, attr.length == (raw as NSString).length else {
      return raw
    }
    let ns = attr.string as NSString
    var hasDarkRun = false
    var runs: [(range: NSRange, drop: Bool)] = []
    attr.enumerateAttributes(in: NSRange(location: 0, length: attr.length), options: []) { _, r, _ in
      let sub = ns.substring(with: r)
      if sub.allSatisfy({ $0.isWhitespace }) {
        runs.append((r, false))
        return
      }
      if let ink = inkMetrics(from: attr, at: r.location) {
        let isDrop = (ink.alpha > 0.0 && ink.alpha < 0.55)
          || (ink.alpha >= 0.55 && ink.lum > 0.78 && ink.lum < 0.97 && ink.chroma < 0.10)
        if !isDrop { hasDarkRun = true }
        runs.append((r, isDrop))
      } else {
        hasDarkRun = true
        runs.append((r, false))
      }
    }
    guard hasDarkRun, runs.contains(where: \.drop) else { return raw }
    var out = ""
    out.reserveCapacity(ns.length)
    for run in runs where !run.drop {
      out.append(ns.substring(with: run.range))
    }
    return out
  }

  static func extractWords(page: PDFPage, language: String) -> [[String: Any]] {
    guard let text = page.string, !text.isEmpty else { return [] }
    let rawWords = PdfWordGrouper.group(text: text, language: language) { range in
      selectionRect(for: range, page: page)
    }
    let cleaned = filterWatermarks(rawWords, page: page, text: text)
    return PdfWordGrouper.attachClearanceAbove(cleaned)
  }

  /// Affine transform mapping crop-box-local PDF space (y-up) to display space (y-up).
  static func rotationTransform(_ page: PDFPage) -> CGAffineTransform {
    let b = page.bounds(for: box)
    let w = b.width, h = b.height
    let rot: CGAffineTransform
    switch normalizedRotation(page) {
    case 90: rot = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
    case 180: rot = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
    case 270: rot = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
    default: rot = .identity
    }
    return CGAffineTransform(translationX: -b.minX, y: -b.minY).concatenating(rot)
  }

  /// Shared with Android. Keep a decoded BGRA page below 16 MiB even
  /// for unusually tall scans or an accidentally enormous target width.
  static func rasterSize(_ size: CGSize, targetWidth: CGFloat) -> CGSize? {
    guard size.width.isFinite, size.height.isFinite, targetWidth.isFinite,
          size.width > 0, size.height > 0, targetWidth > 0 else { return nil }
    let ratio = size.height / size.width
    guard ratio.isFinite, ratio > 0 else { return nil }
    let width = min(2560, max(360, targetWidth.rounded()),
                    4096 / ratio, (4_194_304 / ratio).squareRoot())
    return CGSize(width: max(1, floor(width)), height: max(1, floor(width * ratio)))
  }

  /// Renders the displayed page (crop box + rotation) on white.
  static func render(page: PDFPage, targetWidth: CGFloat) -> CGImage? {
    guard let cgPage = page.pageRef else { return nil }
    let size = displaySize(page)
    guard let pixels = rasterSize(size, targetWidth: targetWidth) else { return nil }
    let pxW = Int(pixels.width), pxH = Int(pixels.height)
    guard let ctx = CGContext(
      data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { return nil }
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: pixels.width / size.width, y: pixels.height / size.height)
    ctx.concatenate(rotationTransform(page))
    ctx.clip(to: page.bounds(for: box))
    ctx.drawPDFPage(cgPage)
    return ctx.makeImage()
  }
}
