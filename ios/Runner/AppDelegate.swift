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
  static let maxBytes: Int64 = 150 * 1024 * 1024

  private static var pendingEvents: [[String: Any]] = []
  private static var channel: FlutterMethodChannel?
  private static var dartReady = false
  private static let ioQueue = DispatchQueue(label: "com.wang.yudu.incoming", qos: .userInitiated)

  static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "lingfer/incoming_files", binaryMessenger: registrar.messenger())
    channel = ch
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

  /// Copies [url] into `tmp/incoming_imports` and validates it. Returns a channel event.
  static func stage(_ url: URL) -> [String: Any] {
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
      if accessed { url.stopAccessingSecurityScopedResource() }
      cleanupInboxFileIfNeeded(url)
    }

    let rawName = url.lastPathComponent
    let baseTitle = stripKnownExtension(rawName)
    let fm = FileManager.default

    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) }
      ?? ((try? fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0)
    if size > maxBytes {
      return ["error": "file_too_large", "displayName": rawName]
    }

    let inboxDir = fm.temporaryDirectory.appendingPathComponent("incoming_imports", isDirectory: true)
    try? fm.createDirectory(at: inboxDir, withIntermediateDirectories: true)
    let staged = inboxDir.appendingPathComponent(UUID().uuidString)
    do {
      try fm.copyItem(at: url, to: staged)
    } catch {
      return ["error": "read_failed", "displayName": rawName]
    }

    guard let ext = detectSupportedExtension(fileURL: staged, displayName: rawName) else {
      try? fm.removeItem(at: staged)
      return ["error": "unsupported_format", "displayName": rawName]
    }
    let finalURL = inboxDir.appendingPathComponent("\(UUID().uuidString)_\(sanitize(baseTitle))\(ext)")
    do {
      try fm.moveItem(at: staged, to: finalURL)
    } catch {
      try? fm.removeItem(at: staged)
      return ["error": "read_failed", "displayName": rawName]
    }
    return ["path": finalURL.path, "displayName": baseTitle, "extension": ext]
  }

  /// Content sniffing identical to Android `IncomingFileInbox.detectSupportedExtension`.
  static func detectSupportedExtension(fileURL: URL, displayName: String) -> String? {
    guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
    defer { try? handle.close() }
    let prefix = handle.readData(ofLength: 8192)
    let lowerName = displayName.lowercased()

    // 1. PDF magic `%PDF-` (may be preceded by whitespace/BOM within the first 1 KB)
    let head1k = prefix.prefix(1024)
    if String(decoding: head1k, as: UTF8.self).contains("%PDF-")
      || String(data: head1k, encoding: .isoLatin1)?.contains("%PDF-") == true {
      return ".pdf"
    }

    // 2. ZIP: accept only valid EPUB (reject .docx/.pptx/.xlsx/.zip)
    if prefix.count >= 4, prefix[0] == 0x50, prefix[1] == 0x4B, prefix[2] == 0x03, prefix[3] == 0x04 {
      let headLatin = String(data: prefix, encoding: .isoLatin1) ?? ""
      if headLatin.contains("mimetypeapplication/epub+zip") { return ".epub" }
      let fileSize = (try? handle.seekToEnd()) ?? 0
      let tailLen: UInt64 = min(fileSize, 256 * 1024)
      try? handle.seek(toOffset: fileSize - tailLen)
      let tail = handle.readData(ofLength: Int(tailLen))
      let tailLatin = String(data: tail, encoding: .isoLatin1) ?? ""
      if tailLatin.contains("META-INF/container.xml") && !tailLatin.contains("word/document.xml") {
        return ".epub"
      }
      return nil
    }

    // 3. Plain text: `.txt` name without binary NUL bytes
    if lowerName.hasSuffix(".txt") && !prefix.contains(0x00) {
      return ".txt"
    }
    return nil
  }

  static func stripKnownExtension(_ name: String) -> String {
    let lower = name.lowercased()
    for ext in [".pdf", ".epub", ".txt"] where lower.hasSuffix(ext) {
      return String(name.dropLast(ext.count))
    }
    return name
  }

  private static func sanitize(_ title: String) -> String {
    let cleaned = title.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
    return String(cleaned.prefix(80))
  }

  private static func cleanupInboxFileIfNeeded(_ url: URL) {
    if url.path.contains("/Documents/Inbox/") {
      try? FileManager.default.removeItem(at: url)
    }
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
