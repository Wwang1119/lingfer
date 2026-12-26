import Foundation

/// Pure Foundation staging for SceneDelegate, also exercised by the host test.
enum IncomingDocument {
  static let maxBytes: Int64 = 150 * 1024 * 1024

  static func stage(
    _ url: URL,
    baseDirectory: URL = FileManager.default.temporaryDirectory,
    limit: Int64 = maxBytes
  ) -> [String: Any] {
    let fm = FileManager.default
    let name = String(url.lastPathComponent.unicodeScalars
      .filter { !CharacterSet.controlCharacters.contains($0) }
      .map(String.init).joined().prefix(300))
    let failure = ["error": "read_failed", "displayName": name]
    guard url.isFileURL else { return failure }
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }

    let root = baseDirectory.appendingPathComponent("incoming_imports", isDirectory: true)
    let temporary = root.appendingPathComponent(UUID().uuidString)
    do {
      let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
      guard values.isRegularFile == true, values.isSymbolicLink != true else { return failure }
      if let size = values.fileSize, Int64(size) > limit {
        return ["error": "file_too_large", "displayName": name]
      }
      try fm.createDirectory(at: root, withIntermediateDirectories: true)
      guard try root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true,
            fm.createFile(atPath: temporary.path, contents: nil) else { return failure }
      defer { try? fm.removeItem(at: temporary) }

      let input = try FileHandle(forReadingFrom: url)
      defer { try? input.close() }
      let output = try FileHandle(forWritingTo: temporary)
      var total: Int64 = 0
      do {
        defer { try? output.close() }
        while let chunk = try input.read(upToCount: 64 * 1024), !chunk.isEmpty {
          total += Int64(chunk.count)
          if total > limit { return ["error": "file_too_large", "displayName": name] }
          try output.write(contentsOf: chunk)
        }
      }
      guard total > 0 else { return failure }
      guard let ext = detectSupportedExtension(fileURL: temporary, displayName: name) else {
        return ["error": "unsupported_format", "displayName": name]
      }
      // A long or non-ASCII display name never becomes part of the staged path.
      let staged = root.appendingPathComponent(UUID().uuidString + ext)
      try fm.moveItem(at: temporary, to: staged)
      if let documents = fm.urls(for: .documentDirectory, in: .userDomainMask).first,
         isManagedInboxCopy(url, documents: documents) {
        try? fm.removeItem(at: url)
      }
      let title = stripKnownExtension(name).trimmingCharacters(in: .whitespacesAndNewlines)
      return ["path": staged.path, "displayName": title.isEmpty ? "导入文档" : title, "extension": ext]
    } catch {
      return failure
    }
  }

  static func isManagedInboxCopy(_ url: URL, documents: URL) -> Bool {
    let inbox = documents.appendingPathComponent("Inbox", isDirectory: true)
    guard (try? inbox.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
          (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else { return false }
    return url.resolvingSymlinksInPath().deletingLastPathComponent().path == inbox.resolvingSymlinksInPath().path
  }

  /// Content sniffing identical to Android `IncomingFileInbox.detectSupportedExtension`.
  static func detectSupportedExtension(fileURL: URL, displayName: String) -> String? {
    guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
    defer { try? handle.close() }
    let prefix = handle.readData(ofLength: 8192)
    let lowerName = displayName.lowercased()

    // 1. ZIP: accept only valid EPUB (reject .docx/.pptx/.xlsx/.zip)
    if prefix.count >= 4, prefix[0] == 0x50, prefix[1] == 0x4B, prefix[2] == 0x03, prefix[3] == 0x04 {
      if prefix.range(of: Data("mimetypeapplication/epub+zip".utf8)) != nil { return ".epub" }
      let fileSize = (try? handle.seekToEnd()) ?? 0
      let tailLen: UInt64 = min(fileSize, 256 * 1024)
      try? handle.seek(toOffset: fileSize - tailLen)
      let tail = handle.readData(ofLength: Int(tailLen))
      if tail.range(of: Data("META-INF/container.xml".utf8)) != nil &&
          tail.range(of: Data("word/document.xml".utf8)) == nil {
        return ".epub"
      }
      return nil
    }

    // 2. A TXT manual can mention a PDF signature in the prose.
    let txt = lowerName.hasSuffix(".txt")
    if let marker = prefix.prefix(1024).range(of: Data("%PDF-".utf8)) {
      let before = prefix[..<marker.lowerBound]
      let bom = before.starts(with: [0xef, 0xbb, 0xbf]) ? 3 : 0
      if !txt || before.dropFirst(bom).allSatisfy({ $0 == 32 || (9...13).contains($0) }) {
        return ".pdf"
      }
    }

    // 3. Only accept a BOM for UTF-16. Dart validates the full stream.
    guard txt else { return nil }
    if prefix.starts(with: [0xfe, 0xff]) || prefix.starts(with: [0xff, 0xfe]) {
      guard prefix.count >= 4, prefix.count.isMultiple(of: 2) else { return nil }
      for i in stride(from: 2, to: prefix.count, by: 2) {
        if prefix[i] == 0 && prefix[i + 1] == 0 { return nil }
      }
      return ".txt"
    }
    if !prefix.contains(0x00) { return ".txt" }
    return nil
  }

  static func stripKnownExtension(_ name: String) -> String {
    let lower = name.lowercased()
    for ext in [".pdf", ".epub", ".txt"] where lower.hasSuffix(ext) {
      return String(name.dropLast(ext.count))
    }
    return name
  }
}
