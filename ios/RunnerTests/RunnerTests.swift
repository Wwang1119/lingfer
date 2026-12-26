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

@MainActor
final class NativeTabBarTests: XCTestCase {
  func testGlassTabsKeepVoiceOverFocusAndDisableStaleActivation() throws {
    let host = LingferNativeBottomBarHostView(frame: CGRect(x: 0, y: 0, width: 228, height: 62))
    var choices: [Int] = []
    host.onSelectTab = { choices.append($0) }
    host.applyState(["mode": "glass", "selectedIndex": 0, "badgeCount": 174], animated: false)
    host.layoutIfNeeded()
    let tabs = try XCTUnwrap(host.subviews.first as? LingferGlassCapsuleBarView)
    tabs.layoutIfNeeded()
    XCTAssertTrue(host.bounds.contains(tabs.frame))
    let initial = try XCTUnwrap(tabs.accessibilityElements as? [UIAccessibilityElement])
    XCTAssertEqual(initial.count, 3)
    XCTAssertTrue(initial[0].accessibilityTraits.contains(.selected))
    XCTAssertEqual(initial[1].accessibilityLabel, "生词")
    XCTAssertEqual(initial[1].accessibilityValue, "今天待复习 174 个词")
    XCTAssertEqual(initial[1].accessibilityFrameInContainerSpace.width, 76, accuracy: 0.01)
    XCTAssertTrue(initial[1].accessibilityActivate())
    host.applyState(["selectedIndex": 1, "badgeCount": 0, "themeKind": "dark"], animated: false)
    host.frame.size.width = 394
    host.layoutIfNeeded()
    tabs.layoutIfNeeded()
    let updated = try XCTUnwrap(tabs.accessibilityElements as? [UIAccessibilityElement])
    XCTAssertTrue(initial[1] === updated[1])
    XCTAssertNil(initial[1].accessibilityValue)
    XCTAssertTrue(initial[1].accessibilityTraits.contains(.selected))
    XCTAssertFalse(initial[0].accessibilityTraits.contains(.selected))
    XCTAssertGreaterThan(updated[1].accessibilityFrameInContainerSpace.width, 76)
    host.applyState(["isRouteCurrent": false], animated: false)
    XCTAssertFalse(tabs.isUserInteractionEnabled)
    XCTAssertTrue(tabs.accessibilityElementsHidden)
    XCTAssertFalse(initial[2].accessibilityActivate())
    host.applyState(["isRouteCurrent": true], animated: false)
    XCTAssertTrue(initial[2].accessibilityActivate())
    host.applyState(["mode": "uitabbar"], animated: false)
    XCTAssertFalse(initial[1].accessibilityActivate())
    XCTAssertEqual(choices, [1, 2])
  }

  func testSystemTabsForwardOnlyVisibleOwnedItemsAndKeepFullBadge() throws {
    let host = LingferNativeBottomBarHostView(frame: CGRect(x: 0, y: 0, width: 230, height: 64))
    var choices: [Int] = []
    host.onSelectTab = { choices.append($0) }
    host.applyState(["mode": "uitabbar", "selectedIndex": 1, "badgeCount": 205], animated: false)
    host.layoutIfNeeded()
    let tabs = try XCTUnwrap(host.subviews.first as? UITabBar)
    XCTAssertTrue(host.bounds.contains(tabs.frame))
    let item = try XCTUnwrap(tabs.selectedItem)
    XCTAssertEqual(item.tag, 1)
    XCTAssertEqual(item.badgeValue, "99+")
    XCTAssertEqual(item.accessibilityValue, "今天待复习 205 个词")
    host.tabBar(tabs, didSelect: item)
    host.tabBar(tabs, didSelect: UITabBarItem(title: "Other", image: nil, tag: 1))
    host.applyState(["isRouteCurrent": false, "badgeCount": 0], animated: false)
    XCTAssertNil(item.badgeValue)
    XCTAssertNil(item.accessibilityValue)
    host.tabBar(tabs, didSelect: item)
    host.applyState(["mode": "glass", "isRouteCurrent": true], animated: false)
    host.tabBar(tabs, didSelect: item)
    XCTAssertEqual(choices, [1])
  }
}

@MainActor
final class NativeMenuTests: XCTestCase {
  func testDismissalIsDeliveredExactlyOnceAndOldSelectionsCannotEscape() {
    let button = LingferPullDownButton(type: .system)
    let first = UIContextMenuConfiguration(identifier: nil, previewProvider: nil, actionProvider: nil)
    let second = UIContextMenuConfiguration(identifier: nil, previewProvider: nil, actionProvider: nil)
    var events: [[String: Any]] = []
    button.onEvent = { events.append($0) }
    XCTAssertTrue(button.replaceRevision(1))
    XCTAssertFalse(button.replaceRevision(1))
    button.beginMenu(first)
    button.recordSelection(id: "camera", revision: 1)
    button.recordSelection(id: "photos", revision: 1)
    XCTAssertEqual(events.count, 1)
    button.finishMenu(first)
    button.finishMenu(first)
    XCTAssertEqual(events.compactMap { $0["visible"] as? Bool }, [true, false])
    XCTAssertEqual(events.compactMap { $0["selectedId"] as? String }, ["camera"])
    button.beginMenu(first)
    button.recordSelection(id: "files", revision: 1)
    XCTAssertTrue(button.replaceRevision(2))
    button.beginMenu(second)
    button.recordSelection(id: "stale", revision: 1)
    button.finishMenu(first)
    button.recordSelection(id: "catalog", revision: 2)
    button.finishMenu(second)
    XCTAssertEqual(events.compactMap { $0["selectedId"] as? String }, ["camera", "catalog"])
    XCTAssertEqual(events.compactMap { $0["presentation"] as? Int }, [1, 1, 2, 2, 3, 3])
    button.isEnabled = false
    button.beginMenu(first)
    button.recordSelection(id: "disabled", revision: 2)
    button.finishMenu(first)
    XCTAssertEqual(events.count, 6)
  }

  func testNativeMenuStructureUsesFirstLevelSectionsAndLanguageSelection() throws {
    let menu = NativePullDownMenuPlatformView.buildMenu(sections: [
      [["id": "photo", "title": "从相册选取"], ["id": "", "title": "Invalid"]],
      [["id": "catalog", "title": "精选原著"]]
    ]) { _ in XCTFail("did not select") }
    XCTAssertEqual(menu.children.count, 2)
    for child in menu.children {
      let section = try XCTUnwrap(child as? UIMenu)
      XCTAssertTrue(section.options.contains(.displayInline))
      XCTAssertEqual(section.children.count, 1)
    }
    let single = NativePullDownMenuPlatformView.buildMenu(sections: [
      [["id": "en", "title": "英语", "selected": true]]
    ]) { _ in XCTFail("did not select") }
    let action = try XCTUnwrap(single.children.first as? UIAction)
    XCTAssertEqual(action.identifier.rawValue, "en")
    XCTAssertEqual(action.state, .on)
  }
}
