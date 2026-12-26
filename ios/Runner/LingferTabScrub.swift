import Foundation

/// A drag may preview a different tab, but only the router commits it.
struct LingferTabScrub {
  private(set) var candidate: Int?
  private(set) var position: CGFloat = 0
  var isActive: Bool { candidate != nil }

  mutating func begin(at selected: Int) {
    candidate = selected
    position = CGFloat(selected)
  }

  /// Returns true when crossing into another slot, for one haptic per crossing.
  mutating func update(x: CGFloat, width: CGFloat, rtl: Bool, reduceMotion: Bool) -> Bool {
    guard let previous = candidate, x.isFinite, width.isFinite, width > 10 else {
      cancel()
      return false
    }
    let raw = (x - 5) / ((width - 10) / 3) - 0.5
    let bounded = max(0, min(2, rtl ? 2 - raw : raw))
    let next = Int(bounded.rounded())
    position = reduceMotion ? CGFloat(next) : bounded
    candidate = next
    return previous != next
  }

  mutating func cancel() {
    candidate = nil
  }

  mutating func finish(selected: Int) -> Int? {
    defer { cancel() }
    return candidate == selected ? nil : candidate
  }
}
