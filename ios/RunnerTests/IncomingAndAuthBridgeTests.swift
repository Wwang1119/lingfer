import Foundation
import XCTest

@testable import Runner

/// Verifies `IncomingFileBridge` content sniffing / staging limits and
/// `SecureAuthStoreBridge` fresh-install Keychain purge parity with Android.
final class IncomingAndAuthBridgeTests: XCTestCase {
  private var tempDir: URL!

  override func setUpWithError() throws {
    tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("lingfer_bridge_tests_\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    if let tempDir {
      try? FileManager.default.removeItem(at: tempDir)
    }
  }

  func testIncomingDetectsPdfMagicEvenWithLeadingWhitespace() throws {
    let url = tempDir.appendingPathComponent("paper.bin")
    let data = Data("  \n%PDF-1.7\n1 0 obj\n".utf8)
    try data.write(to: url)

    XCTAssertEqual(IncomingFileBridge.detectSupportedExtension(fileURL: url, displayName: "paper.bin"), ".pdf")
    let staged = IncomingFileBridge.stage(url)
    XCTAssertEqual(staged["extension"] as? String, ".pdf")
    XCTAssertEqual(staged["displayName"] as? String, "paper.bin")
    if let stagedPath = staged["path"] as? String {
      XCTAssertTrue(FileManager.default.fileExists(atPath: stagedPath))
      try? FileManager.default.removeItem(atPath: stagedPath)
    }
  }

  func testIncomingAcceptsEpubZipAndRejectsDocxZip() throws {
    let epubUrl = tempDir.appendingPathComponent("book.epub")
    var epubBytes = Data([0x50, 0x4B, 0x03, 0x04, 0x14, 0x00])
    epubBytes.append(Data("mimetypeapplication/epub+zip".utf8))
    try epubBytes.write(to: epubUrl)
    XCTAssertEqual(IncomingFileBridge.detectSupportedExtension(fileURL: epubUrl, displayName: "book.epub"), ".epub")

    let fakeEpubDocxUrl = tempDir.appendingPathComponent("disguised.epub")
    var docxBytes = Data([0x50, 0x4B, 0x03, 0x04, 0x14, 0x00])
    docxBytes.append(Data("word/document.xml".utf8))
    try docxBytes.write(to: fakeEpubDocxUrl)
    XCTAssertNil(IncomingFileBridge.detectSupportedExtension(fileURL: fakeEpubDocxUrl, displayName: "disguised.epub"))
    let rejected = IncomingFileBridge.stage(fakeEpubDocxUrl)
    XCTAssertEqual(rejected["error"] as? String, "unsupported_format")
  }

  func testIncomingAcceptsUtf8TxtAndRejectsBinaryWithTxtExtension() throws {
    let txtUrl = tempDir.appendingPathComponent("notes.txt")
    try Data("Chapter 1\nCall me Ishmael.".utf8).write(to: txtUrl)
    let ok = IncomingFileBridge.stage(txtUrl)
    XCTAssertEqual(ok["extension"] as? String, ".txt")
    XCTAssertEqual(ok["displayName"] as? String, "notes")
    if let p = ok["path"] as? String {
      try? FileManager.default.removeItem(atPath: p)
    }

    let binUrl = tempDir.appendingPathComponent("corrupt.txt")
    try Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x0D, 0x0A]).write(to: binUrl)
    let bad = IncomingFileBridge.stage(binUrl)
    XCTAssertEqual(bad["error"] as? String, "unsupported_format")
  }

  func testFreshInstallMarkerPurgesKeychainOnceThenPreserves() {
    let suiteName = "com.wang.yudu.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    // A test reinstall must never purge the app's own credentials.
    let store = KeychainStore(service: suiteName)
    XCTAssertTrue(store.write("test_reinstall_probe", value: "stale_token"))
    defer { store.clearAll() }

    // 1. Fresh install (marker absent in UserDefaults) -> purges Keychain and sets marker
    SecureAuthStoreBridge.purgeKeychainIfFreshInstall(defaults: defaults, store: store)
    XCTAssertEqual(store.read("test_reinstall_probe"), "")
    XCTAssertTrue(defaults.bool(forKey: SecureAuthStoreBridge.installMarkerKey))

    // 2. Normal cold restart (marker present) -> preserves saved session in Keychain
    XCTAssertTrue(store.write("test_reinstall_probe", value: "active_token"))
    SecureAuthStoreBridge.purgeKeychainIfFreshInstall(defaults: defaults, store: store)
    XCTAssertEqual(store.read("test_reinstall_probe"), "active_token")
  }
}
