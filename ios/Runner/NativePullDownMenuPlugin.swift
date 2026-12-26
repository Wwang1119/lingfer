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

    button.onEvent = { [weak self] event in
      self?.channel.invokeMethod("onMenuVisibilityChanged", arguments: event)
    }

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "updateConfig", let config = call.arguments as? [String: Any] {
        result(self.applyConfig(config))
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    if let initial = args {
      applyConfig(initial)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView {
    containerView
  }

  @discardableResult
  private func applyConfig(_ config: [String: Any]) -> Bool {
    guard let revision = config["revision"] as? Int,
          let enabled = config["enabled"] as? Bool,
          let rawSections = config["sections"] as? [[[String: Any]]] else { return false }
    guard button.replaceRevision(revision) else { return true }
    let themeKind = (config["themeKind"] as? String) ?? "light"
    let style: UIUserInterfaceStyle = (themeKind == "dark") ? .dark : .light
    containerView.overrideUserInterfaceStyle = style
    button.overrideUserInterfaceStyle = style

    button.accessibilityElementsHidden = !enabled
    button.isEnabled = enabled
    button.isUserInteractionEnabled = enabled

    if let a11y = config["accessibilityLabel"] as? String, !a11y.isEmpty {
      button.accessibilityLabel = a11y
    }

    button.menu = Self.buildMenu(sections: rawSections) { [weak button] itemId in
      button?.recordSelection(id: itemId, revision: revision)
    }
    return button.menu?.children.isEmpty == false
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

/// A menu can outlive the route that opened it. Pair its configuration and
/// dismissal, then send the final selection together with the close event.
/// The button and its container own the appearance, never the entire window.
final class LingferPullDownButton: UIButton {
  var onEvent: (([String: Any]) -> Void)?
  private var pendingSelectedId: String?
  private var revision = 0
  private var presentation = 0
  private var active: UIContextMenuConfiguration?

  func replaceRevision(_ next: Int) -> Bool {
    guard next > revision else { return false }
    cancelMenu()
    revision = next
    return true
  }

  func recordSelection(id: String, revision: Int) {
    guard active != nil, self.revision == revision, pendingSelectedId == nil,
          isEnabled, isUserInteractionEnabled, !id.isEmpty else { return }
    pendingSelectedId = id
    UISelectionFeedbackGenerator().selectionChanged()
  }

  private func notify(visible: Bool, selected: String? = nil) {
    var event: [String: Any] = [
      "revision": revision,
      "presentation": presentation,
      "visible": visible
    ]
    if let selected { event["selectedId"] = selected }
    onEvent?(event)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil { cancelMenu() }
  }

  func beginMenu(_ config: UIContextMenuConfiguration) {
    guard isEnabled, isUserInteractionEnabled, revision > 0 else { return }
    cancelMenu()
    active = config
    presentation += 1
    notify(visible: true)
  }

  private func cancelMenu() {
    guard active != nil else { return }
    pendingSelectedId = nil
    active = nil
    notify(visible: false)
  }

  func finishMenu(_ config: UIContextMenuConfiguration) {
    guard let displayed = active,
          displayed === config || (displayed.identifier as? NSObject)?.isEqual(config.identifier) == true
    else { return }
    active = nil
    let chosen = pendingSelectedId
    pendingSelectedId = nil
    notify(visible: false, selected: isEnabled && isUserInteractionEnabled ? chosen : nil)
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
    beginMenu(configuration)
    super.contextMenuInteraction(
      interaction,
      willDisplayMenuFor: configuration,
      animator: animator
    )
    let impact = UIImpactFeedbackGenerator(style: .light)
    impact.impactOccurred(intensity: 0.78)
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
    let closing = presentation
    let finalize: () -> Void = { [weak self] in
      guard let self, self.presentation == closing else { return }
      self.finishMenu(configuration)
    }
    if let animator {
      animator.addCompletion(finalize)
    } else {
      DispatchQueue.main.async(execute: finalize)
    }
  }
}
