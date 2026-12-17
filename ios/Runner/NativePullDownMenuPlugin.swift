import Flutter
import UIKit

/// Native iOS `UIMenu` platform view (`lingfer/ios_pull_down_menu`) backing
/// Bookshelf `+` and Settings `原文语言` pull-down controls (`Scheme A` / `P1` / `R3`).
///
/// Uses a real `UIButton` (`showsMenuAsPrimaryAction = true`) so iOS renders
/// authentic system frosted / Liquid Glass material, one-finger press-and-glide
/// scrub selection, native SF Symbols, checkmarks, subtitles, inline section
/// separators, and Taptic Engine feedback.
final class NativePullDownMenuPlugin: NSObject {
  static func register(with registrar: FlutterPluginRegistrar) {
    let factory = NativePullDownMenuViewFactory(messenger: registrar.messenger())
    registrar.register(factory, withId: "lingfer/ios_pull_down_menu")
  }
}

final class NativePullDownMenuViewFactory: NSObject, FlutterPlatformViewFactory {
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
    NativePullDownMenuPlatformView(
      frame: frame,
      viewId: viewId,
      args: args as? [String: Any],
      messenger: messenger
    )
  }
}

final class NativePullDownMenuPlatformView: NSObject, FlutterPlatformView {
  private let containerView: UIView
  private let button: LingferPullDownButton
  private let channel: FlutterMethodChannel

  init(
    frame: CGRect,
    viewId: Int64,
    args: [String: Any]?,
    messenger: FlutterBinaryMessenger
  ) {
    containerView = UIView(frame: frame)
    containerView.backgroundColor = .clear
    containerView.isOpaque = false
    containerView.clipsToBounds = false

    button = LingferPullDownButton(type: .system)
    button.frame = containerView.bounds
    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    button.backgroundColor = .clear
    button.tintColor = .clear
    button.isOpaque = false
    button.showsMenuAsPrimaryAction = true
    if #available(iOS 15.0, *) {
      button.changesSelectionAsPrimaryAction = false
    }
    containerView.addSubview(button)

    channel = FlutterMethodChannel(
      name: "lingfer/ios_pull_down_menu_\(viewId)",
      binaryMessenger: messenger
    )
    super.init()

    button.onMenuVisibilityChanged = { [weak self] isVisible in
      self?.channel.invokeMethod("onMenuVisibilityChanged", arguments: isVisible)
    }
    button.onItemSelected = { [weak self] selectedId in
      self?.channel.invokeMethod("onItemSelected", arguments: selectedId)
    }

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "updateConfig", let config = call.arguments as? [String: Any] {
        self.applyConfig(config)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    if let initial = args {
      applyConfig(initial)
    }
  }

  func view() -> UIView {
    containerView
  }

  private func applyConfig(_ config: [String: Any]) {
    let themeKind = (config["themeKind"] as? String) ?? "light"
    let style: UIUserInterfaceStyle = (themeKind == "dark") ? .dark : .light
    containerView.overrideUserInterfaceStyle = style
    button.targetInterfaceStyle = style
    button.overrideUserInterfaceStyle = style

    let enabled = (config["enabled"] as? Bool) ?? true
    button.isEnabled = enabled
    button.isUserInteractionEnabled = enabled

    if let a11y = config["accessibilityLabel"] as? String, !a11y.isEmpty {
      button.accessibilityLabel = a11y
    }

    let rawSections = (config["sections"] as? [[[String: Any]]]) ?? []
    button.menu = Self.buildMenu(sections: rawSections) { [weak button] itemId in
      button?.recordSelection(id: itemId)
    }
  }

  static func buildMenu(
    sections: [[[String: Any]]],
    onSelect: @escaping (String) -> Void
  ) -> UIMenu {
    var builtSections: [UIMenuElement] = []

    for section in sections {
      var actions: [UIAction] = []
      for item in section {
        guard let id = item["id"] as? String,
              let title = item["title"] as? String,
              !id.isEmpty,
              !title.isEmpty
        else { continue }

        let primarySymbol = item["sfSymbol"] as? String
        let fallbackSymbol = item["fallbackSfSymbol"] as? String
        let image = Self.resolveSymbol(primary: primarySymbol, fallback: fallbackSymbol)
        let isSelected = (item["selected"] as? Bool) ?? false
        let isDestructive = (item["destructive"] as? Bool) ?? false
        let attrs: UIMenuElement.Attributes = isDestructive ? [.destructive] : []
        let state: UIMenuElement.State = isSelected ? .on : .off

        let action = UIAction(
          title: title,
          image: image,
          identifier: UIAction.Identifier(id),
          attributes: attrs,
          state: state
        ) { _ in
          onSelect(id)
        }
        if #available(iOS 16.0, *),
           let subtitle = item["subtitle"] as? String,
           !subtitle.isEmpty {
          action.subtitle = subtitle
        }
        actions.append(action)
      }

      guard !actions.isEmpty else { continue }
      if sections.count == 1 {
        builtSections.append(contentsOf: actions)
      } else {
        builtSections.append(
          UIMenu(title: "", options: .displayInline, children: actions)
        )
      }
    }

    return UIMenu(title: "", children: builtSections)
  }

  private static func resolveSymbol(primary: String?, fallback: String?) -> UIImage? {
    if let p = primary, !p.isEmpty, let img = UIImage(systemName: p) {
      return img
    }
    if let f = fallback, !f.isEmpty, let img = UIImage(systemName: f) {
      return img
    }
    return nil
  }
}

/// Custom `UIButton` coordinating attachment anchor, window appearance style,
/// Taptic Engine feedback, and post-dismissal single-dispatch callback delivery.
final class LingferPullDownButton: UIButton {
  var targetInterfaceStyle: UIUserInterfaceStyle = .light
  var onMenuVisibilityChanged: ((Bool) -> Void)?
  var onItemSelected: ((String) -> Void)?

  private var pendingSelectedId: String?
  private var savedWindowStyle: UIUserInterfaceStyle?

  func recordSelection(id: String) {
    guard pendingSelectedId == nil else { return }
    pendingSelectedId = id
    let generator = UISelectionFeedbackGenerator()
    generator.selectionChanged()
  }

  override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
    if bounds.width <= 68 {
      return CGPoint(x: bounds.midX, y: bounds.maxY + 4)
    }
    return CGPoint(x: max(bounds.midX, bounds.maxX - 38), y: bounds.maxY + 4)
  }

  override func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction,
    willDisplayMenuFor configuration: UIContextMenuConfiguration,
    animator: UIContextMenuInteractionAnimating?
  ) {
    pendingSelectedId = nil
    if let win = window {
      savedWindowStyle = win.overrideUserInterfaceStyle
      win.overrideUserInterfaceStyle = targetInterfaceStyle
    }
    super.contextMenuInteraction(
      interaction,
      willDisplayMenuFor: configuration,
      animator: animator
    )
    let impact = UIImpactFeedbackGenerator(style: .light)
    impact.impactOccurred(intensity: 0.78)
    onMenuVisibilityChanged?(true)
  }

  override func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction,
    willEndFor configuration: UIContextMenuConfiguration,
    animator: UIContextMenuInteractionAnimating?
  ) {
    super.contextMenuInteraction(
      interaction,
      willEndFor: configuration,
      animator: animator
    )
    onMenuVisibilityChanged?(false)

    let finalize = { [weak self] in
      guard let self else { return }
      if let win = self.window, let prev = self.savedWindowStyle {
        win.overrideUserInterfaceStyle = prev
      }
      self.savedWindowStyle = nil
      if let chosen = self.pendingSelectedId {
        self.pendingSelectedId = nil
        self.onItemSelected?(chosen)
      }
    }

    if let animator {
      animator.addCompletion(finalize)
    } else {
      DispatchQueue.main.async(execute: finalize)
    }
  }
}
