import Flutter
import UIKit

/// Native iOS 26+ switchable bottom navigation plugin (`P2 · 让底栏有连续感`).
///
/// Provides:
/// 1. `lingfer/ios_accessibility` method channel (`isReduceTransparencyEnabled`,
///    `isReduceMotionEnabled`).
/// 2. `lingfer/ios_bottom_tab_bar` platform view supporting two native comparison
///    targets driven strictly by Dart's `StatefulNavigationShell` (`router.dart`):
///    - `"glass"`: Localized native Liquid Glass container (`UIGlassContainerEffect`
///      + interactive `UIGlassEffect`) with a mid-flight interruptible sliding
///      pill, continuous finger-tracking scrub, and exact 1/3 touch zones.
///    - `"uitabbar"`: System `UITabBar` (iOS 26+ Liquid Glass tab bar) with
///      SF Symbols, review badge, and same-tab re-tap forwarding.
///    Both automatically fall back to crisp solid surfaces (`清晰实底`) when
///    Reduce Transparency is enabled or on `< iOS 26`, and simplify transitions
///    when Reduce Motion is enabled.
final class NativeBottomTabBarPlugin: NSObject {
  static func register(with registrar: FlutterPluginRegistrar) {
    let accChannel = FlutterMethodChannel(
      name: "lingfer/ios_accessibility",
      binaryMessenger: registrar.messenger()
    )
    accChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "isReduceTransparencyEnabled":
        result(UIAccessibility.isReduceTransparencyEnabled)
      case "isReduceMotionEnabled":
        result(UIAccessibility.isReduceMotionEnabled)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let factory = NativeBottomTabBarViewFactory(messenger: registrar.messenger())
    registrar.register(factory, withId: "lingfer/ios_bottom_tab_bar")
  }
}

final class NativeBottomTabBarViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    NativeBottomTabBarPlatformView(
      frame: frame,
      viewId: viewId,
      args: args as? [String: Any],
      messenger: messenger
    )
  }
}

final class NativeBottomTabBarPlatformView: NSObject, FlutterPlatformView {
  private let hostView: LingferNativeBottomBarHostView
  private let channel: FlutterMethodChannel

  init(
    frame: CGRect,
    viewId: Int64,
    args: [String: Any]?,
    messenger: FlutterBinaryMessenger
  ) {
    channel = FlutterMethodChannel(
      name: "lingfer/ios_bottom_tab_bar_\(viewId)",
      binaryMessenger: messenger
    )
    hostView = LingferNativeBottomBarHostView(frame: frame)
    hostView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    super.init()

    hostView.onSelectTab = { [weak self] index in
      self?.channel.invokeMethod("onTabSelected", arguments: index)
    }
    if let initial = args {
      hostView.applyState(initial, animated: false)
    }

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "updateState":
        if let dict = call.arguments as? [String: Any] {
          self.hostView.applyState(dict, animated: true)
        }
        result(self.hostView.isEmbeddedInFlutterView)
      case "isAttached":
        result(self.hostView.isEmbeddedInFlutterView)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView {
    hostView
  }
}

final class LingferNativeBottomBarHostView: UIView, UITabBarDelegate {
  var onSelectTab: ((Int) -> Void)?

  private var mode: String = "glass"
  private var selectedIndex: Int = 0
  private var badgeCount: Int = 0
  private var themeKind: String = "light"

  private var systemTabBar: UITabBar?
  private var glassBarView: LingferGlassCapsuleBarView?

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    clipsToBounds = false

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(accessibilityChanged),
      name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(accessibilityChanged),
      name: UIAccessibility.reduceMotionStatusDidChangeNotification,
      object: nil
    )
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  /// Returns `true` when `FlutterPlatformViewsController` attached our
  /// `ChildClippingView` into a live `FlutterView` (`hostView ->
  /// FlutterTouchInterceptingView -> ChildClippingView -> FlutterView`).
  /// If `onCreate` raced pre-scene implicit engine warmup (`flutterView == nil`),
  /// this is `false` so Dart can self-heal by recreating the `UiKitView` once
  /// `FlutterViewController` connects.
  var isEmbeddedInFlutterView: Bool {
    if window != nil { return true }
    return superview?.superview?.superview != nil
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
      if systemTabBar == nil && glassBarView == nil {
        rebuildHierarchy()
      }
      refreshActiveModeAppearance(animated: false)
      setNeedsLayout()
    }
  }

  @objc private func accessibilityChanged() {
    refreshActiveModeAppearance(animated: false)
  }

  func applyState(_ args: [String: Any], animated: Bool) {
    let nextMode = (args["mode"] as? String) ?? mode
    let nextIdx = max(0, min(2, (args["selectedIndex"] as? Int) ?? selectedIndex))
    let nextBadge = max(0, (args["badgeCount"] as? Int) ?? badgeCount)
    let nextTheme = (args["themeKind"] as? String) ?? themeKind
    let isRouteCurrent = (args["isRouteCurrent"] as? Bool) ?? true

    isUserInteractionEnabled = isRouteCurrent
    accessibilityElementsHidden = !isRouteCurrent

    let modeChanged = nextMode != mode || (systemTabBar == nil && glassBarView == nil)
    mode = nextMode
    selectedIndex = nextIdx
    badgeCount = nextBadge
    themeKind = nextTheme

    overrideUserInterfaceStyle = (themeKind == "dark") ? .dark : .light

    if modeChanged {
      rebuildHierarchy()
    }
    refreshActiveModeAppearance(animated: animated && !modeChanged)
  }

  private func rebuildHierarchy() {
    systemTabBar?.removeFromSuperview()
    systemTabBar = nil
    glassBarView?.removeFromSuperview()
    glassBarView = nil

    if mode == "uitabbar" {
      let tb = UITabBar()
      tb.delegate = self
      let symCfg = UIImage.SymbolConfiguration(pointSize: 16.5, weight: .medium)
      let item0 = UITabBarItem(
        title: "书架",
        image: UIImage(systemName: "book", withConfiguration: symCfg),
        selectedImage: UIImage(systemName: "book.fill", withConfiguration: symCfg)
      )
      item0.tag = 0
      let item1 = UITabBarItem(
        title: "生词",
        image: UIImage(systemName: "bookmark", withConfiguration: symCfg),
        selectedImage: UIImage(systemName: "bookmark.fill", withConfiguration: symCfg)
      )
      item1.tag = 1
      let item2 = UITabBarItem(
        title: "设置",
        image: UIImage(systemName: "slider.horizontal.3", withConfiguration: symCfg),
        selectedImage: UIImage(systemName: "slider.horizontal.3", withConfiguration: symCfg)
      )
      item2.tag = 2
      tb.items = [item0, item1, item2]
      addSubview(tb)
      systemTabBar = tb
    } else {
      let gb = LingferGlassCapsuleBarView()
      gb.onSelectTab = { [weak self] idx in
        self?.onSelectTab?(idx)
      }
      addSubview(gb)
      glassBarView = gb
    }
    setNeedsLayout()
  }

  private func brandColor() -> UIColor {
    if themeKind == "dark" {
      return UIColor(red: 0.561, green: 0.659, blue: 0.784, alpha: 1.0)
    }
    return UIColor(red: 0.086, green: 0.157, blue: 0.255, alpha: 1.0)
  }

  private func secondaryInkColor() -> UIColor {
    switch themeKind {
    case "dark":
      return UIColor(red: 0.608, green: 0.624, blue: 0.663, alpha: 1.0)
    case "sepia":
      return UIColor(red: 0.431, green: 0.376, blue: 0.302, alpha: 1.0)
    default:
      return UIColor(red: 0.420, green: 0.435, blue: 0.467, alpha: 1.0)
    }
  }

  private func solidFallbackSurfaceColor() -> UIColor {
    switch themeKind {
    case "dark":
      return UIColor(red: 0.125, green: 0.137, blue: 0.161, alpha: 0.98)
    case "sepia":
      return UIColor(red: 0.984, green: 0.961, blue: 0.902, alpha: 0.98)
    default:
      return UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.98)
    }
  }

  private func refreshActiveModeAppearance(animated: Bool) {
    let brand = brandColor()
    let secondary = secondaryInkColor()
    let amber = UIColor(red: 0.788, green: 0.541, blue: 0.106, alpha: 1.0)

    if let tb = systemTabBar, let items = tb.items, items.count == 3 {
      tb.tintColor = brand
      tb.unselectedItemTintColor = secondary
      items[1].badgeValue = badgeCount > 0 ? (badgeCount > 99 ? "99+" : "\(badgeCount)") : nil
      items[1].badgeColor = amber
      tb.selectedItem = items[selectedIndex]

      let useSolid = UIAccessibility.isReduceTransparencyEnabled
      if #available(iOS 26.0, *), !useSolid {
        // Allow iOS 26+ UITabBar to render authentic system Liquid Glass capsule.
        tb.layer.cornerRadius = 0
        tb.clipsToBounds = false
      } else {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = solidFallbackSurfaceColor()
        tb.standardAppearance = appearance
        tb.scrollEdgeAppearance = appearance
        tb.layer.cornerRadius = 28
        tb.layer.cornerCurve = .continuous
        tb.clipsToBounds = true
      }
    }

    if let gb = glassBarView {
      gb.configure(
        selectedIndex: selectedIndex,
        badgeCount: badgeCount,
        themeKind: themeKind,
        brand: brand,
        secondary: secondary,
        solidSurface: solidFallbackSurfaceColor(),
        animated: animated
      )
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let maxW: CGFloat = bounds.width >= 560 ? 340 : 360
    let targetW = min(max(240, bounds.width - 48), maxW)
    let x = (bounds.width - targetW) / 2.0

    if let tb = systemTabBar {
      let tbW = min(max(260, bounds.width - 32), bounds.width >= 560 ? 360 : 380)
      let tbX = (bounds.width - tbW) / 2.0
      let naturalH = tb.sizeThatFits(CGSize(width: tbW, height: bounds.height)).height
      let h = min(bounds.height, max(54, naturalH))
      tb.frame = CGRect(x: tbX, y: (bounds.height - h) / 2.0, width: tbW, height: h)
    }
    if let gb = glassBarView {
      gb.frame = CGRect(x: x, y: 0, width: targetW, height: bounds.height)
    }
  }

  // Forward only touches landing inside the centered bar so outer margins
  // pass taps cleanly to underlying scroll views.
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    if let tb = systemTabBar, tb.frame.contains(point) { return true }
    if let gb = glassBarView, gb.frame.contains(point) { return true }
    return false
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    let generator = UISelectionFeedbackGenerator()
    generator.selectionChanged()
    onSelectTab?(max(0, min(2, item.tag)))
  }
}

/// Localized native Liquid Glass capsule (`UIGlassContainerEffect` + `UIGlassEffect`
/// on iOS 26+) with mid-flight interruptible pill animation and finger scrubbing.
final class LingferGlassCapsuleBarView: UIView {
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
  private var lastPanReportedIdx: Int = 0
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
    interactiveContent.addGestureRecognizer(pan)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  private var lastThemeKind: String = "light"

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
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
    self.lastThemeKind = themeKind

    let reduceTransparency = UIAccessibility.isReduceTransparencyEnabled
    let isDark = (themeKind == "dark")

    if #available(iOS 26.0, *), !reduceTransparency, glassCapsuleView != nil {
      rebindGlassEffectIfNeeded(themeKind: themeKind)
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
      titleLabels[i].font = UIFont.systemFont(ofSize: 11, weight: active ? .semibold : .medium)
    }

    if badgeCount > 0 {
      badgeLabel.isHidden = false
      badgeLabel.text = badgeCount > 99 ? "99+" : "\(badgeCount)"
      badgeLabel.layer.borderColor = solidSurface.withAlphaComponent(1.0).cgColor
    } else {
      badgeLabel.isHidden = true
    }

    if animated && prevIdx != self.selectedIndex {
      animatePill(to: CGFloat(self.selectedIndex))
    } else if pillAnimator?.isRunning != true {
      pillSlotPos = CGFloat(self.selectedIndex)
      layoutPillFrame()
    }
    rebuildAccessibilityElements()
  }

  private func animatePill(to target: CGFloat) {
    let clamped = max(0, min(2, target))
    if let running = pillAnimator, running.isRunning {
      if let presFrame = selectionPill.layer.presentation()?.frame {
        let inset: CGFloat = 5.0
        let slotW = max(1, (bounds.width - inset * 2) / 3.0)
        pillSlotPos = max(0, min(2, (presFrame.minX - inset) / slotW))
      }
      running.stopAnimation(true)
      selectionPill.frame = pillFrame(for: pillSlotPos)
    }

    pillSlotPos = clamped
    let targetFrame = pillFrame(for: clamped)
    selectionPill.layer.cornerRadius = targetFrame.height / 2.0
    if UIAccessibility.isReduceMotionEnabled {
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
    return CGRect(x: inset + slotPos * slotW, y: inset, width: slotW, height: h)
  }

  private func layoutPillFrame() {
    let frame = pillFrame(for: pillSlotPos)
    selectionPill.frame = frame
    selectionPill.layer.cornerRadius = frame.height / 2.0
  }

  @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
    let pt = recognizer.location(in: interactiveContent)
    let slotW = max(1, bounds.width / 3.0)
    let idx = max(0, min(2, Int(pt.x / slotW)))
    feedback.selectionChanged()
    animatePill(to: CGFloat(idx))
    onSelectTab?(idx)
  }

  @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
    let inset: CGFloat = 5.0
    let slotW = max(1, (bounds.width - inset * 2) / 3.0)
    let pt = recognizer.location(in: interactiveContent)

    switch recognizer.state {
    case .began:
      pillAnimator?.stopAnimation(true)
      lastPanReportedIdx = selectedIndex
      feedback.prepare()
    case .changed:
      let raw = ((pt.x - inset) / slotW) - 0.5
      pillSlotPos = max(0, min(2, raw))
      layoutPillFrame()
      let nearest = max(0, min(2, Int(round(pillSlotPos))))
      if nearest != lastPanReportedIdx {
        lastPanReportedIdx = nearest
        feedback.selectionChanged()
        onSelectTab?(nearest)
      }
    case .ended, .cancelled, .failed:
      animatePill(to: CGFloat(selectedIndex))
    default:
      break
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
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
      let cx = inset + (CGFloat(i) + 0.5) * slotW
      iconViews[i].frame = CGRect(x: cx - 11, y: 11, width: 22, height: 21)
      titleLabels[i].frame = CGRect(x: inset + CGFloat(i) * slotW, y: 35, width: slotW, height: 15)
    }

    if !badgeLabel.isHidden {
      let textW = max(15, (badgeLabel.text as NSString?)?.size(withAttributes: [.font: badgeLabel.font!]).width ?? 10) + 7
      let cx1 = inset + 1.5 * slotW
      badgeLabel.frame = CGRect(x: cx1 + 2, y: 7, width: textW, height: 15)
    }
    rebuildAccessibilityElements()
  }

  private func rebuildAccessibilityElements() {
    guard bounds.width > 0 else { return }
    let slotW = bounds.width / 3.0
    var elems: [UIAccessibilityElement] = []
    for i in 0..<3 {
      let el = UIAccessibilityElement(accessibilityContainer: self)
      if i == 1 && badgeCount > 0 {
        el.accessibilityLabel = "\(titles[i])，待复习 \(badgeCount) 个"
      } else {
        el.accessibilityLabel = titles[i]
      }
      el.accessibilityTraits = (i == selectedIndex) ? [.button, .selected] : [.button]
      el.accessibilityFrameInContainerSpace = CGRect(
        x: CGFloat(i) * slotW,
        y: 0,
        width: slotW,
        height: bounds.height
      )
      elems.append(el)
    }
    accessibilityElements = elems
  }
}
