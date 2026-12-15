import Flutter
import Security
import UIKit

/// Generic-password Keychain helper scoped to a single service name.
struct KeychainStore {
  let service: String

  func read(_ account: String) -> String {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return "" }
    return String(data: data, encoding: .utf8) ?? ""
  }

  func write(_ account: String, value: String) {
    delete(account)
    guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
    let attrs: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    SecItemAdd(attrs as CFDictionary, nil)
  }

  func delete(_ account: String) {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
    ]
    SecItemDelete(query as CFDictionary)
  }

  func clearAll() {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
    ]
    SecItemDelete(query as CFDictionary)
  }
}

/// `lingfer/secure_auth_store` — mirrors Android `SecureAuthStore` (AndroidKeyStore).
///
/// iOS Keychain items survive app deletion while Android KeyStore keys do not.
/// To keep both platforms consistent (a reinstall always starts signed out), the
/// Keychain is purged on the first launch after install, detected via a
/// UserDefaults marker (UserDefaults *is* wiped on uninstall).
enum SecureAuthStoreBridge {
  static let store = KeychainStore(service: "com.wang.yudu.auth")
  static let installMarkerKey = "lingfer.auth.keychainInstallMarker.v1"

  static func purgeKeychainIfFreshInstall(defaults: UserDefaults = .standard) {
    guard !defaults.bool(forKey: installMarkerKey) else { return }
    store.clearAll()
    defaults.set(true, forKey: installMarkerKey)
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    purgeKeychainIfFreshInstall()
    let ch = FlutterMethodChannel(name: "lingfer/secure_auth_store", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      let key = (args?["key"] as? String) ?? ""
      switch call.method {
      case "readSecret":
        result(key.isEmpty ? "" : store.read(key))
      case "writeSecret":
        if !key.isEmpty { store.write(key, value: (args?["value"] as? String) ?? "") }
        result(nil)
      case "deleteSecret":
        if !key.isEmpty { store.delete(key) }
        result(nil)
      case "clearAll":
        store.clearAll()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SecureAuthStoreBridge") {
      SecureAuthStoreBridge.register(with: registrar)
    }
  }
}
