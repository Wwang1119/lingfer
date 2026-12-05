import Flutter
import UIKit

enum IncomingFileBridge {
  private static var pendingEvents: [[String: Any]] = []
  private static var channel: FlutterMethodChannel?

  static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "lingfer/incoming_files", binaryMessenger: registrar.messenger())
    channel = ch
    ch.setMethodCallHandler { call, result in
      if call.method == "consumePendingEvents" {
        let snapshot = pendingEvents
        pendingEvents.removeAll()
        result(snapshot)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func handleOpenURL(_ url: URL) {
    guard url.isFileURL else { return }
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
      if accessed { url.stopAccessingSecurityScopedResource() }
    }

    let rawName = url.lastPathComponent
    let baseTitle = url.deletingPathExtension().lastPathComponent
    let fm = FileManager.default
    let inboxDir = fm.temporaryDirectory.appendingPathComponent("incoming_imports", isDirectory: true)
    try? fm.createDirectory(at: inboxDir, withIntermediateDirectories: true)

    let extLower = "." + url.pathExtension.lowercased()
    let supported = [".pdf", ".epub", ".txt"].contains(extLower)
    if !supported {
      cleanupInboxFileIfNeeded(url)
      emit(["error": "unsupported_format", "displayName": rawName])
      return
    }

    let dest = inboxDir.appendingPathComponent("\(UUID().uuidString)_\(baseTitle)\(extLower)")
    do {
      if fm.fileExists(atPath: dest.path) {
        try fm.removeItem(at: dest)
      }
      try fm.copyItem(at: url, to: dest)
      cleanupInboxFileIfNeeded(url)
      emit([
        "path": dest.path,
        "displayName": baseTitle,
        "extension": extLower,
      ])
    } catch {
      cleanupInboxFileIfNeeded(url)
      emit(["error": "read_failed", "displayName": rawName])
    }
  }

  private static func cleanupInboxFileIfNeeded(_ url: URL) {
    if url.path.contains("/Documents/Inbox/") {
      try? FileManager.default.removeItem(at: url)
    }
  }

  private static func emit(_ event: [String: Any]) {
    DispatchQueue.main.async {
      if let ch = channel {
        ch.invokeMethod("onIncomingEvent", arguments: event)
      } else {
        pendingEvents.append(event)
      }
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL, url.isFileURL {
      IncomingFileBridge.handleOpenURL(url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if url.isFileURL {
      IncomingFileBridge.handleOpenURL(url)
      return true
    }
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VisionOcrPlugin") {
      VisionOcrPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PdfKitPlugin") {
      PdfKitPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ShareStatePlugin") {
      ShareStatePlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IncomingFileBridge") {
      IncomingFileBridge.register(with: registrar)
    }
  }
}
