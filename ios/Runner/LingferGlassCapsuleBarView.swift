import UIKit

private final class LingferTabAccessibilityElement: UIAccessibilityElement {
  var activate: (() -> Bool)?

  override func accessibilityActivate() -> Bool {
    activate?() ?? false
  }
}

/// The custom glass tab bar previews movement locally. A single completed
/// selection is sent to Flutter, which owns the active route.
final class LingferGlassCapsuleBarView: UIView, UIGestureRecognizerDelegate {
  var onSelectTab: ((Int) -> Void)?

  private let solidBackdropView = UIView()
  private var glassContainerView: UIVisualEffectView?
  private var glassCapsuleView: UIVisualEffectView?
  private let interactiveContent = UIView()
  private let selectionPill = UIView()

  private var iconViews: [UIImageView] = []
  private var titleLabels: [UILabel] = []
  private let badgeLabel = UILabel()

  private var selectedIndex: Int = 0
  private var badgeCount: Int = 0
  private var pillSlotPos: CGFloat = 0.0
  private var pillAnimator: UIViewPropertyAnimator?
  private var scrub = LingferTabScrub()
  private var previousSize = CGSize.zero
  private var previousRTL = false
  private var rtl: Bool { effectiveUserInterfaceLayoutDirection == .rightToLeft }
  private var canSelect: Bool {
    isUserInteractionEnabled && !accessibilityElementsHidden && !isHidden
      && superview?.isUserInteractionEnabled == true && onSelectTab != nil
  }
  private lazy var accessibleTabs: [LingferTabAccessibilityElement] = titles.indices.map { i in
    let element = LingferTabAccessibilityElement(accessibilityContainer: self)
    element.activate = { [weak self] in self?.selectTab(i) ?? false }
    return element
  }
  private let feedback = UISelectionFeedbackGenerator()

  private let titles = ["书架", "生词", "设置"]
  private let icons = ["book", "bookmark", "slider.horizontal.3"]
  private let activeIcons = ["book.fill", "bookmark.fill", "slider.horizontal.3"]

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    clipsToBounds = false

    solidBackdropView.layer.cornerCurve = .continuous
    solidBackdropView.layer.borderWidth = 0.85
    addSubview(solidBackdropView)

    if #available(iOS 26.0, *) {
      let containerEffect = UIGlassContainerEffect()
      containerEffect.spacing = 8
      let outer = UIVisualEffectView(effect: containerEffect)
      let glass = UIGlassEffect(style: .regular)
      glass.isInteractive = true
      let inner = UIVisualEffectView(effect: glass)
      inner.cornerConfiguration = .capsule()
      outer.contentView.addSubview(inner)
      addSubview(outer)
      glassContainerView = outer
      glassCapsuleView = inner
    }

    interactiveContent.backgroundColor = .clear
    addSubview(interactiveContent)

    selectionPill.layer.cornerCurve = .continuous
    selectionPill.layer.borderWidth = 0.75
    interactiveContent.addSubview(selectionPill)

    for i in 0..<3 {
      let iv = UIImageView()
      iv.contentMode = .scaleAspectFit
      iv.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 17.5, weight: .medium)
      interactiveContent.addSubview(iv)
      iconViews.append(iv)

      let lbl = UILabel()
      lbl.text = titles[i]
      lbl.textAlignment = .center
      lbl.font = UIFont.systemFont(ofSize: 11, weight: .medium)
      interactiveContent.addSubview(lbl)
      titleLabels.append(lbl)
    }

    badgeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .bold)
    badgeLabel.textColor = UIColor(red: 0.969, green: 0.961, blue: 0.937, alpha: 1.0)
    badgeLabel.backgroundColor = UIColor(red: 0.788, green: 0.541, blue: 0.106, alpha: 1.0)
    badgeLabel.textAlignment = .center
    badgeLabel.layer.cornerRadius = 8.0
    badgeLabel.layer.borderWidth = 1.2
    badgeLabel.layer.masksToBounds = true
    badgeLabel.isHidden = true
    interactiveContent.addSubview(badgeLabel)

    let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
    interactiveContent.addGestureRecognizer(tap)

    let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
    pan.maximumNumberOfTouches = 1
    pan.delegate = self
    interactiveContent.addGestureRecognizer(pan)
    isAccessibilityElement = false
    accessibilityElements = accessibleTabs
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  private var lastThemeKind: String = "light"

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil {
      resetIndicator()
    } else {
      rebindGlassEffectIfNeeded(themeKind: lastThemeKind)
      setNeedsLayout()
    }
  }

  private func rebindGlassEffectIfNeeded(themeKind: String) {
    let reduceTransparency = UIAccessibility.isReduceTransparencyEnabled
    if #available(iOS 26.0, *), !reduceTransparency, let inner = glassCapsuleView {
      glassContainerView?.isHidden = false
      solidBackdropView.isHidden = true
      let glass = UIGlassEffect(style: .regular)
      glass.isInteractive = true
      switch themeKind {
      case "sepia":
        glass.tintColor = UIColor(red: 0.98, green: 0.95, blue: 0.87, alpha: 0.28)
      case "dark":
        glass.tintColor = UIColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 0.34)
      default:
        glass.tintColor = UIColor(white: 1.0, alpha: 0.18)
      }
      inner.effect = glass
    }
  }

  func configure(
    selectedIndex: Int,
    badgeCount: Int,
    themeKind: String,
    brand: UIColor,
    secondary: UIColor,
    solidSurface: UIColor,
    animated: Bool
  ) {
    let prevIdx = self.selectedIndex
    self.selectedIndex = max(0, min(2, selectedIndex))
    self.badgeCount = badgeCount
    let themeChanged = self.lastThemeKind != themeKind
    self.lastThemeKind = themeKind

    let reduceTransparency = UIAccessibility.isReduceTransparencyEnabled
    let isDark = (themeKind == "dark")

    if #available(iOS 26.0, *), !reduceTransparency, glassCapsuleView != nil {
      if themeChanged || glassContainerView?.isHidden != false || solidBackdropView.isHidden == false {
        rebindGlassEffectIfNeeded(themeKind: themeKind)
      }
    } else {
      glassContainerView?.isHidden = true
      solidBackdropView.isHidden = false
      solidBackdropView.backgroundColor = solidSurface
      solidBackdropView.layer.borderColor = (
        isDark ? UIColor(white: 1.0, alpha: 0.12) : UIColor(red: 0.086, green: 0.157, blue: 0.255, alpha: 0.08)
      ).cgColor
    }

    switch themeKind {
    case "dark":
      selectionPill.backgroundColor = UIColor(red: 0.561, green: 0.659, blue: 0.784, alpha: 0.22)
      selectionPill.layer.borderColor = UIColor(white: 1.0, alpha: 0.16).cgColor
    case "sepia":
      selectionPill.backgroundColor = UIColor(red: 1.0, green: 0.992, blue: 0.969, alpha: 0.82)
      selectionPill.layer.borderColor = UIColor(red: 0.086, green: 0.157, blue: 0.255, alpha: 0.08).cgColor
    default:
      selectionPill.backgroundColor = UIColor(white: 1.0, alpha: 0.84)
      selectionPill.layer.borderColor = UIColor(red: 0.086, green: 0.157, blue: 0.255, alpha: 0.08).cgColor
    }

    for i in 0..<3 {
      let active = (i == self.selectedIndex)
      iconViews[i].image = UIImage(systemName: active ? activeIcons[i] : icons[i])
      iconViews[i].tintColor = active ? brand : secondary
      titleLabels[i].textColor = active ? brand : secondary
      let font = UIFont.systemFont(ofSize: 11, weight: active ? .semibold : .medium)
      titleLabels[i].font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
        for: font, maximumPointSize: 15, compatibleWith: traitCollection
      )
    }

    if badgeCount > 0 {
      badgeLabel.isHidden = false
      badgeLabel.text = badgeCount > 99 ? "99+" : "\(badgeCount)"
      badgeLabel.layer.borderColor = solidSurface.withAlphaComponent(1.0).cgColor
    } else {
      badgeLabel.isHidden = true
    }

    if !canSelect || !animated {
      resetIndicator()
    } else if prevIdx != self.selectedIndex {
      scrub.cancel()
      animatePill(to: CGFloat(self.selectedIndex))
    } else if !scrub.isActive && pillAnimator?.isRunning != true {
      resetIndicator()
    }
    // Badge width can change without a resize (e.g. 9 to 10 to 99+).
    setNeedsLayout()
    updateAccessibilityElements()
  }

  private func resetIndicator() {
    scrub.cancel()
    stopAnimation()
    pillSlotPos = CGFloat(selectedIndex)
    layoutPillFrame()
  }

  private func stopAnimation() {
    if pillAnimator?.state == .active { pillAnimator?.stopAnimation(true) }
    pillAnimator = nil
  }

  private func animatePill(to target: CGFloat) {
    let clamped = max(0, min(2, target))
    if let running = pillAnimator, running.isRunning {
      if let presFrame = selectionPill.layer.presentation()?.frame {
        let inset: CGFloat = 5.0
        let slotW = max(1, (bounds.width - inset * 2) / 3.0)
        let visual = max(0, min(2, (presFrame.minX - inset) / slotW))
        pillSlotPos = rtl ? 2 - visual : visual
      }
      stopAnimation()
      selectionPill.frame = pillFrame(for: pillSlotPos)
    }

    pillSlotPos = clamped
    let targetFrame = pillFrame(for: clamped)
    selectionPill.layer.cornerRadius = targetFrame.height / 2.0
    if UIAccessibility.isReduceMotionEnabled || selectionPill.frame == targetFrame {
      selectionPill.frame = targetFrame
      return
    }

    let animator = UIViewPropertyAnimator(duration: 0.24, dampingRatio: 0.88) { [weak self] in
      guard let self = self else { return }
      self.selectionPill.frame = targetFrame
    }
    animator.isUserInteractionEnabled = true
    pillAnimator = animator
    animator.startAnimation()
  }

  private func pillFrame(for slotPos: CGFloat) -> CGRect {
    let inset: CGFloat = 5.0
    let slotW = max(1, (bounds.width - inset * 2) / 3.0)
    let h = max(10, bounds.height - inset * 2)
    return CGRect(x: inset + (rtl ? 2 - slotPos : slotPos) * slotW, y: inset, width: slotW, height: h)
  }

  private func layoutPillFrame() {
    let frame = pillFrame(for: pillSlotPos)
    selectionPill.frame = frame
    selectionPill.layer.cornerRadius = frame.height / 2.0
  }

  @discardableResult
  private func selectTab(_ index: Int) -> Bool {
    guard canSelect, titles.indices.contains(index) else { return false }
    scrub.cancel()
    feedback.selectionChanged()
    animatePill(to: CGFloat(index))
    onSelectTab?(index)
    return true
  }

  @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
    let point = recognizer.location(in: interactiveContent)
    guard bounds.contains(point), bounds.width > 0 else { return }
    let index = min(2, Int(3 * point.x / bounds.width))
    selectTab(rtl ? 2 - index : index)
  }

  override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    guard canSelect else { return false }
    guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
    let velocity = pan.velocity(in: interactiveContent)
    return abs(velocity.x) > abs(velocity.y)
  }

  @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
    guard canSelect, recognizer.numberOfTouches <= 1 else {
      resetIndicator()
      return
    }
    switch recognizer.state {
    case .began:
      stopAnimation()
      scrub.begin(at: selectedIndex)
      feedback.prepare()
      fallthrough
    case .changed:
      guard scrub.isActive else { return }
      let changed = scrub.update(
        x: recognizer.location(in: interactiveContent).x,
        width: bounds.width,
        rtl: rtl,
        reduceMotion: UIAccessibility.isReduceMotionEnabled
      )
      guard scrub.isActive else { resetIndicator(); return }
      pillSlotPos = scrub.position
      layoutPillFrame()
      if changed { feedback.selectionChanged() }
    case .ended:
      guard scrub.isActive else { return }
      let target = scrub.finish(selected: selectedIndex)
      animatePill(to: CGFloat(target ?? selectedIndex))
      if let target { onSelectTab?(target) }
    case .cancelled, .failed:
      guard scrub.isActive else { return }
      scrub.cancel()
      animatePill(to: CGFloat(selectedIndex))
    default:
      break
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if previousSize != bounds.size || previousRTL != rtl {
      previousSize = bounds.size
      previousRTL = rtl
      resetIndicator()
    }
    solidBackdropView.frame = bounds
    solidBackdropView.layer.cornerRadius = bounds.height / 2.0
    glassContainerView?.frame = bounds
    glassCapsuleView?.frame = bounds
    interactiveContent.frame = bounds

    if pillAnimator?.isRunning != true {
      layoutPillFrame()
    }

    let inset: CGFloat = 5.0
    let slotW = max(1, (bounds.width - inset * 2) / 3.0)
    for i in 0..<3 {
      let x = inset + CGFloat(rtl ? 2 - i : i) * slotW
      let cx = x + 0.5 * slotW
      iconViews[i].frame = CGRect(x: cx - 11, y: 11, width: 22, height: 21)
      titleLabels[i].frame = CGRect(x: x, y: 32, width: slotW, height: 21)
    }

    if !badgeLabel.isHidden {
      let textW = max(15, (badgeLabel.text as NSString?)?.size(withAttributes: [.font: badgeLabel.font!]).width ?? 10) + 7
      let cx1 = inset + 1.5 * slotW
      badgeLabel.frame = CGRect(x: cx1 + 2, y: 7, width: textW, height: 15)
    }
    updateAccessibilityElements()
  }

  private func updateAccessibilityElements() {
    let slotW = bounds.width / 3
    for (i, el) in accessibleTabs.enumerated() {
      el.accessibilityLabel = titles[i]
      el.accessibilityValue = i == 1 && badgeCount > 0 ? "今天待复习 \(badgeCount) 个词" : nil
      el.accessibilityTraits = i == selectedIndex ? [.button, .selected] : [.button]
      el.accessibilityFrameInContainerSpace = CGRect(
        x: CGFloat(rtl ? 2 - i : i) * slotW, y: 0, width: slotW, height: bounds.height
      )
    }
  }
}
