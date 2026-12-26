import Foundation

var scrub = LingferTabScrub()
for rtl in [true, false] {
  for reduced in [true, false] {
    for width: CGFloat in [170, 240, 289, 320, 360] {
      for initial in 0...2 {
        for expected in 0...2 {
          let x = 5 + (CGFloat(rtl ? 2 - expected : expected) + 0.5) * ((width - 10) / 3)
          scrub.begin(at: initial)
          let crossed = scrub.update(x: x, width: width, rtl: rtl, reduceMotion: reduced)
          precondition(crossed == (initial != expected))
          precondition(!scrub.update(x: x, width: width, rtl: rtl, reduceMotion: reduced))
          precondition(abs(scrub.position - CGFloat(expected)) < 0.01)
          precondition(scrub.finish(selected: initial) == (initial == expected ? nil : expected))
          precondition(scrub.finish(selected: initial) == nil)
        }
      }
    }
  }
}
scrub.begin(at: 0)
precondition(scrub.update(x: 185, width: 310, rtl: false, reduceMotion: false))
precondition(scrub.position > 1 && scrub.position < 1.5)
precondition(!scrub.update(x: 185, width: 310, rtl: false, reduceMotion: true))
precondition(scrub.position == 1)
scrub.cancel()
precondition(!scrub.update(x: 900, width: 310, rtl: false, reduceMotion: true))
precondition(scrub.finish(selected: 0) == nil)
for x: CGFloat in [.nan, .infinity, -.infinity] {
  scrub.begin(at: 0)
  precondition(!scrub.update(x: x, width: 310, rtl: false, reduceMotion: false))
  precondition(scrub.finish(selected: 0) == nil)
}
print("Native tab drag passed for both directions, reduced motion and interrupted gestures.")
