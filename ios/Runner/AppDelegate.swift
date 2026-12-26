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

/// `lingfer/app_metadata` — exposes the real installed `CFBundleShortVersionString`
/// and `CFBundleVersion` (`P4 · 设置页读取真实版本和构建号`), mirroring Android
/// `PackageManager.getPackageInfo`.
enum AppMetadataBridge {
  static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "lingfer/app_metadata", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      guard call.method == "getVersionInfo" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "2.7.1"
      let build = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "44"
      result([
        "version": version,
        "buildNumber": build,
      ])
    }
  }
}

/// `lingfer/secure_dev_store` — developer credential store, mirroring Android
/// `SecureDevStore` (`FLAG_DEBUGGABLE || R.bool.lingfer_dev_channel`).
/// Enabled ONLY in Debug builds or explicit `LINGFER_DEV_CHANNEL=true` internal
/// builds; never registered in standard production Release builds.
enum SecureDevStoreBridge {
  static var isEnabled: Bool {
    #if DEBUG
      return true
    #else
      return Bundle.main.object(forInfoDictionaryKey: "LingferDevChannelEnabled") as? Bool == true
    #endif
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    guard isEnabled else { return }
    let store = KeychainStore(service: "com.wang.yudu.devstore")
    let ch = FlutterMethodChannel(name: "lingfer/secure_dev_store", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      let key = (args?["key"] as? String) ?? ""
      switch call.method {
      case "readSecret":
        result(key.isEmpty ? "" : store.read(key))
      case "writeSecret":
        if !key.isEmpty { store.write(key, value: (args?["value"] as? String) ?? "") }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// `lingfer/incoming_files` — mirrors Android `IncomingFileInbox` + `MainActivity`.
///
/// Files are staged on a background queue (150 MB cap, content sniffing for
/// PDF / EPUB / TXT). Events are queued natively until Dart has drained
/// `consumePendingEvents` at least once, so multiple files shared during cold
/// start are never dropped by the 1-slot platform channel buffer.
enum IncomingFileBridge {
  private static var pendingEvents: [[String: Any]] = []
  private static var channel: FlutterMethodChannel?
  private static var dartReady = false
  private static let ioQueue = DispatchQueue(label: "com.wang.yudu.incoming", qos: .userInitiated)

  static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "lingfer/incoming_files", binaryMessenger: registrar.messenger())
    channel = ch
    dartReady = false
    ch.setMethodCallHandler { call, result in
      if call.method == "consumePendingEvents" {
        let snapshot = pendingEvents
        pendingEvents.removeAll()
        dartReady = true
        result(snapshot)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func handleOpenURL(_ url: URL) {
    guard url.isFileURL else { return }
    ioQueue.async {
      let event = stage(url)
      DispatchQueue.main.async { emit(event) }
    }
  }

  static func stage(_ url: URL) -> [String: Any] {
    IncomingDocument.stage(url)
  }

  static func detectSupportedExtension(fileURL: URL, displayName: String) -> String? {
    IncomingDocument.detectSupportedExtension(fileURL: fileURL, displayName: displayName)
  }

  private static func emit(_ event: [String: Any]) {
    if dartReady, let ch = channel {
      ch.invokeMethod("onIncomingEvent", arguments: event)
    } else {
      pendingEvents.append(event)
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VisionOcrPlugin") {
      VisionOcrPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PdfKitPlugin") {
      PdfKitPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IncomingFileBridge") {
      IncomingFileBridge.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SecureAuthStoreBridge") {
      SecureAuthStoreBridge.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppMetadataBridge") {
      AppMetadataBridge.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SecureDevStoreBridge") {
      SecureDevStoreBridge.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NativePullDownMenuPlugin") {
      NativePullDownMenuPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NativeBottomTabBarPlugin") {
      NativeBottomTabBarPlugin.register(with: registrar)
    }
  }
}
