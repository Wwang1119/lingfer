import CoreGraphics
import Foundation

/// Port of Android `PdfPageLayoutExtractor.groupGlyphsIntoWords` /
/// `attachClearanceAbove`, so iOS PDFKit emits exactly the same word-span
/// contract (`surface`, normalized `x/y/w/h`, `leadingPunct`, `trailingPunct`,
/// `clearanceAbove`, `suspectMerged`) consumed by Dart `PdfXyCutAnalyzer`.
///
/// PDFKit's `page.string` already carries spaces / line breaks between words, and
/// `PDFPage.characterBounds(at:)` is indexed by glyph (not by string index, which
/// drifts after ligatures). Therefore grouping walks the page string character
/// by character with the Android rules, and each finished word is measured once
/// through a string-range bounds provider (`PDFSelection`), which maps ranges
/// correctly even across ligature glyphs.
struct PdfWordSpan {
  var surface: String
  var x: Double
  var y: Double
  var w: Double
  var h: Double
  var baseline: Double
  var leadingPunct: String
  var trailingPunct: String
  var suspectMerged: Bool
  var range: NSRange = NSRange(location: 0, length: 0)
  var firstCharRange: NSRange = NSRange(location: 0, length: 0)
  var lastCharRange: NSRange = NSRange(location: 0, length: 0)
}

enum PdfWordGrouper {
  static let leadingPunctChars: Set<Character> = Set("([{“‘「『（《【\"'")
  static let trailingPunctChars: Set<Character> = Set(",.;:!?)]”’」』）》】、，。；：！？\"'")

  static func normalizeLigature(_ s: String) -> String {
    return s
      .replacingOccurrences(of: "\u{FB00}", with: "ff")
      .replacingOccurrences(of: "\u{FB01}", with: "fi")
      .replacingOccurrences(of: "\u{FB02}", with: "fl")
      .replacingOccurrences(of: "\u{FB03}", with: "ffi")
      .replacingOccurrences(of: "\u{FB04}", with: "ffl")
  }

  private static func inRange(_ ch: Character, _ lo: UInt32, _ hi: UInt32) -> Bool {
    guard ch.unicodeScalars.count == 1, let v = ch.unicodeScalars.first?.value else { return false }
    return v >= lo && v <= hi
  }

  static func isCoreAlphaNum(_ ch: Character, _ lang: String) -> Bool {
    if inRange(ch, 0x41, 0x5A) || inRange(ch, 0x61, 0x7A) || inRange(ch, 0x30, 0x39) { return true }
    switch lang {
    case "en":
      return false
    case "eu":
      return inRange(ch, 0xC0, 0xD6) || inRange(ch, 0xD8, 0xF6) || inRange(ch, 0xF8, 0x24F)
    case "ja":
      return inRange(ch, 0x3040, 0x30FF) || inRange(ch, 0x3400, 0x4DBF) || inRange(ch, 0x4E00, 0x9FFF) || ch == "\u{3005}"
    case "zh":
      return inRange(ch, 0x3400, 0x4DBF) || inRange(ch, 0x4E00, 0x9FFF)
    default:
      return inRange(ch, 0xC0, 0xD6) || inRange(ch, 0xD8, 0xF6) || inRange(ch, 0xF8, 0x24F)
        || inRange(ch, 0x400, 0x4FF) || inRange(ch, 0x600, 0x6FF) || inRange(ch, 0xAC00, 0xD7AF)
        || inRange(ch, 0x1100, 0x11FF)
    }
  }

  static func isInstantCjkOrKana(_ ch: Character) -> Bool {
    return inRange(ch, 0x3040, 0x30FF) || inRange(ch, 0x3400, 0x4DBF) || inRange(ch, 0x4E00, 0x9FFF) || ch == "\u{3005}"
  }

  static func isWordChar(_ ch: Character, _ lang: String) -> Bool {
    return isCoreAlphaNum(ch, lang) || ch == "'" || ch == "\u{2019}" || ch == "-"
  }

  private static func isCamelInside(_ s: String) -> Bool {
    var prev: Character?
    for c in s {
      if let p = prev, inRange(p, 0x61, 0x7A), inRange(c, 0x41, 0x5A) { return true }
      prev = c
    }
    return false
  }

  private static func isControl(_ ch: Character) -> Bool {
    return !ch.isWhitespace && ch.unicodeScalars.allSatisfy { CharacterSet.controlCharacters.contains($0) }
  }

  /// Groups [text] into word spans. [bounds] returns the normalized display-space
  /// rect (origin top-left) of a UTF-16 range, or nil when it has no geometry.
  static func group(
    text: String,
    language lang: String,
    bounds: (NSRange) -> CGRect?
  ) -> [PdfWordSpan] {
    var result: [PdfWordSpan] = []
    // Word buffer: each entry is one (possibly ligature-expanded) character with its UTF-16 range.
    var buf: [(ch: Character, range: NSRange)] = []
    var leadBuf = ""

    func flush(_ trail: String = "") {
      var chars = buf
      buf.removeAll()
      // Android: trim('\'', '\u2019') then detect trailing hyphen, then trim('-')
      while let f = chars.first, f.ch == "'" || f.ch == "\u{2019}" { chars.removeFirst() }
      while let l = chars.last, l.ch == "'" || l.ch == "\u{2019}" { chars.removeLast() }
      let hadTrailingHyphen = chars.count > 1 && chars.last?.ch == "-"
      while let f = chars.first, f.ch == "-" { chars.removeFirst() }
      while let l = chars.last, l.ch == "-" { chars.removeLast() }
      let surface = String(chars.map { $0.ch == "\u{2019}" ? "'" : $0.ch })
      guard !surface.isEmpty, surface.contains(where: { isCoreAlphaNum($0, lang) }),
            let first = chars.first, let last = chars.last else {
        leadBuf = ""
        return
      }
      let start = first.range.location
      let end = last.range.location + last.range.length
      let fullRange = NSRange(location: start, length: max(1, end - start))
      guard let rect = bounds(fullRange) else {
        leadBuf = ""
        return
      }
      let x = min(max(Double(rect.minX), 0), 1)
      let y = min(max(Double(rect.minY), 0), 1)
      let w = min(max(Double(rect.width), 0.004), 1)
      let h = min(max(Double(rect.height), 0.008), 0.25)
      result.append(PdfWordSpan(
        surface: surface, x: x, y: y, w: w, h: h, baseline: y + h,
        leadingPunct: leadBuf,
        trailingPunct: (hadTrailingHyphen ? "-" : "") + trail,
        suspectMerged: surface.count >= 18 || isCamelInside(surface),
        range: fullRange,
        firstCharRange: first.range,
        lastCharRange: last.range
      ))
      leadBuf = ""
    }

    let ns = text as NSString
    var i = 0
    while i < ns.length {
      let r = ns.rangeOfComposedCharacterSequence(at: i)
      i = r.location + r.length
      let piece = normalizeLigature(ns.substring(with: r))
      for ch in piece {
        if isControl(ch) { continue }
        if ch.isWhitespace {
          if !buf.isEmpty { flush() }
          continue
        }
        if isWordChar(ch, lang) {
          if isInstantCjkOrKana(ch) {
            if !buf.isEmpty { flush() }
            buf.append((ch, r))
            flush()
            continue
          }
          buf.append((ch, r))
        } else if leadingPunctChars.contains(ch) && buf.isEmpty {
          leadBuf.append(ch)
        } else if !buf.isEmpty {
          flush(String(ch))
        } else if trailingPunctChars.contains(ch), !result.isEmpty {
          // Attach stray closing punctuation to the previous word on the same line
          let prev = result[result.count - 1]
          if let pr = bounds(r) {
            let base = Double(pr.maxY)
            if abs(base - prev.baseline) <= max(Double(pr.height), 0.01) {
              result[result.count - 1].trailingPunct.append(ch)
            }
          } else {
            result[result.count - 1].trailingPunct.append(ch)
          }
        }
      }
    }
    if !buf.isEmpty { flush() }
    return result
  }

  static func attachClearanceAbove(_ words: [PdfWordSpan]) -> [[String: Any]] {
    var out: [[String: Any]] = []
    out.reserveCapacity(words.count)
    // Match the Android search: inspect the nearest eligible bottom edges first.
    let edges = words.sorted { $0.y + $0.h < $1.y + $1.h }
    for w in words {
      var nearestBottomAbove = 0.0
      let wRight = w.x + w.w
      let limit = w.y + w.h * 0.22
      var lower = 0
      var upper = edges.count
      while lower < upper {
        let middle = (lower + upper) / 2
        let edge = edges[middle]
        if edge.y + edge.h <= limit { lower = middle + 1 } else { upper = middle }
      }
      for other in edges.prefix(lower).reversed() {
        guard other.baseline < w.baseline - w.h * 0.4 else { continue }
        if min(wRight, other.x + other.w) - max(w.x, other.x) > -0.02 {
          nearestBottomAbove = max(0, other.y + other.h)
          break
        }
      }
      out.append([
        "surface": w.surface,
        "x": w.x, "y": w.y, "w": w.w, "h": w.h,
        "clearanceAbove": max(0.0, w.y - nearestBottomAbove),
        "leadingPunct": w.leadingPunct,
        "trailingPunct": w.trailingPunct,
        "suspectMerged": w.suspectMerged,
      ])
    }
    return out
  }
}
