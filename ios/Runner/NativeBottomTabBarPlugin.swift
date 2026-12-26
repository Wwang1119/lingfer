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

  deinit {
    channel.setMethodCallHandler(nil)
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
  private var systemAppearance: UITabBarAppearance?
  private var systemEdgeAppearance: UITabBarAppearance?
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
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(accessibilityChanged),
      name: UIContentSizeCategory.didChangeNotification,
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
    systemTabBar?.delegate = nil
    systemAppearance = nil
    systemEdgeAppearance = nil
    systemTabBar?.removeFromSuperview()
    systemTabBar = nil
    glassBarView?.onSelectTab = nil
    glassBarView?.removeFromSuperview()
    glassBarView = nil

    if mode == "uitabbar" {
      let tb = UITabBar()
      tb.delegate = self
      systemAppearance = tb.standardAppearance
      systemEdgeAppearance = tb.scrollEdgeAppearance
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
      gb.onSelectTab = { [weak self, weak gb] idx in
        guard let self, let gb, self.glassBarView === gb,
              self.isUserInteractionEnabled, !self.accessibilityElementsHidden else { return }
        self.onSelectTab?(idx)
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
      tb.isUserInteractionEnabled = isUserInteractionEnabled
      tb.accessibilityElementsHidden = accessibilityElementsHidden
      tb.tintColor = brand
      tb.unselectedItemTintColor = secondary
      items[1].badgeValue = badgeCount > 0 ? (badgeCount > 99 ? "99+" : "\(badgeCount)") : nil
      items[1].badgeColor = amber
      items[1].accessibilityValue = badgeCount > 0 ? "今天待复习 \(badgeCount) 个词" : nil
      tb.selectedItem = items[selectedIndex]

      let useSolid = UIAccessibility.isReduceTransparencyEnabled
      if #available(iOS 26.0, *), !useSolid {
        // Allow iOS 26+ UITabBar to render authentic system Liquid Glass capsule.
        if let appearance = systemAppearance { tb.standardAppearance = appearance }
        tb.scrollEdgeAppearance = systemEdgeAppearance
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
      gb.isUserInteractionEnabled = isUserInteractionEnabled
      gb.accessibilityElementsHidden = accessibilityElementsHidden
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
    let targetW = min(bounds.width, max(240, bounds.width - 48), maxW)
    let x = (bounds.width - targetW) / 2.0

    if let tb = systemTabBar {
      let tbW = min(bounds.width, max(260, bounds.width - 32), bounds.width >= 560 ? 360 : 380)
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
    guard isUserInteractionEnabled, bounds.contains(point) else { return false }
    if let tb = systemTabBar, tb.frame.contains(point) { return true }
    if let gb = glassBarView, gb.frame.contains(point) { return true }
    return false
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    guard tabBar === systemTabBar, isUserInteractionEnabled, !accessibilityElementsHidden,
          (0..<3).contains(item.tag), tabBar.items?[item.tag] === item else { return }
    let generator = UISelectionFeedbackGenerator()
    generator.selectionChanged()
    onSelectTab?(item.tag)
  }
}
