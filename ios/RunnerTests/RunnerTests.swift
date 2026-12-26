import UIKit
import XCTest

@testable import Runner

final class RunnerTests: XCTestCase {
  func testInstalledReaderDeclaresOnlySupportedDocumentTypesAndTransport() throws {
    let info = try XCTUnwrap(Bundle.main.infoDictionary)
    let docs = try XCTUnwrap(info["CFBundleDocumentTypes"] as? [[String: Any]])
    let types = docs.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
    XCTAssertEqual(Set(types), ["org.idpf.epub-container", "public.plain-text", "com.adobe.pdf"])
    let transport = try XCTUnwrap(info["NSAppTransportSecurity"] as? [String: Any])
    XCTAssertEqual(transport["NSAllowsArbitraryLoads"] as? Bool, false)
    for key in ["NSCameraUsageDescription", "NSPhotoLibraryUsageDescription"] {
      XCTAssertFalse(try XCTUnwrap(info[key] as? String).isEmpty)
    }
  }

  func testKeychainUpdatesAreIsolatedAndCanBeClearedTwice() {
    let first = KeychainStore(service: UUID().uuidString)
    let second = KeychainStore(service: UUID().uuidString)
    defer {
      first.clearAll()
      second.clearAll()
    }
    XCTAssertTrue(first.write("record", value: "synthetic-first"))
    XCTAssertTrue(second.write("record", value: "synthetic-second"))
    XCTAssertTrue(first.write("record", value: "updated"))
    XCTAssertEqual(first.read("record"), "updated")
    XCTAssertTrue(first.write("record", value: ""))
    XCTAssertTrue(first.delete("record"))
    XCTAssertEqual(first.read("record"), "")
    XCTAssertEqual(second.read("record"), "synthetic-second")
  }

  func testPageRasterRejectsInvalidDimensionsAndCapsLargeScans() throws {
    let scan = CGSize(width: 240, height: 24000)
    let result = try XCTUnwrap(PdfPageGeometry.rasterSize(scan, targetWidth: 16000))
    XCTAssertLessThanOrEqual(result.height, 4096)
    XCTAssertLessThanOrEqual(result.width * result.height, 4194304)
    XCTAssertNil(PdfPageGeometry.rasterSize(.zero, targetWidth: 1200))
    XCTAssertNil(PdfPageGeometry.rasterSize(scan, targetWidth: .infinity))
    XCTAssertNil(PdfPageGeometry.rasterSize(scan, targetWidth: .nan))
  }
}
