import Foundation

/// A 1.2.9 file identity. No client-supplied path or destination URL.
struct LegacyOriginal {
  let folder: String
  let leaf: String
  let size: Int64
  let modified: Int64

  private static let formats: Set<String> = [
    "docx", "doc", "rtf", "mobi", "azw3", "pptx", "xlsx",
    "jpeg", "jpg", "png", "heic", "heif", "webp", "tif", "tiff", "bmp", "gif",
  ]

  func checked(support: URL, documents: URL) -> URL? {
    guard !leaf.hasPrefix("."), size > 0,
      !leaf.unicodeScalars.contains(where: {
        switch $0.value {
        case 0...31, 47, 58, 92, 127...159, 0x202A...0x202E, 0x2066...0x2069: return true
        default: return false
        }
      }),
      Self.formats.contains((leaf as NSString).pathExtension.lowercased())
    else { return nil }
    let base = support.resolvingSymlinksInPath()
    let root: URL
    switch folder {
    case "imported": root = base.appendingPathComponent("Lingfer/ImportedBooks", isDirectory: true)
    case "scans": root = base.appendingPathComponent("Lingfer/ScanBooks", isDirectory: true)
    case "documents":
      root = documents.deletingLastPathComponent().resolvingSymlinksInPath()
        .appendingPathComponent(documents.lastPathComponent, isDirectory: true)
    default: return nil
    }
    let file = root.appendingPathComponent(leaf, isDirectory: false)
    guard file.resolvingSymlinksInPath().path == file.path,
      let info = try? FileManager.default.attributesOfItem(atPath: file.path),
      info[.type] as? FileAttributeType == .typeRegular,
      (info[.size] as? NSNumber)?.int64Value == size,
      let time = info[.modificationDate] as? Date,
      Int64(time.timeIntervalSince1970.rounded(.down)) == modified
    else { return nil }
    return file
  }
}
