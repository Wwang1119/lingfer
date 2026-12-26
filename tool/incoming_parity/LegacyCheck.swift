import Foundation

func checkLegacyCopy(_ root: URL) throws {
  let fm = FileManager.default
  let support = root.appendingPathComponent("Application Support", isDirectory: true)
  let folder = support.appendingPathComponent("Lingfer/ImportedBooks", isDirectory: true)
  let docs = root.appendingPathComponent("Documents", isDirectory: true)
  try fm.createDirectory(at: folder, withIntermediateDirectories: true)
  let leaf = "5ed309af_全 文.DOCX"
  let data = Data(repeating: 7, count: 170_043)
  let original = folder.appendingPathComponent(leaf)
  try data.write(to: original)
  try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 42)], ofItemAtPath: original.path)
  func check(_ name: String, area: String = "imported", time: Int64 = 42, size: Int = 170_043) -> URL? {
    LegacyOriginal(folder: area, leaf: name, size: Int64(size), modified: time)
      .checked(support: support, documents: docs)
  }
  precondition(check(leaf)?.path == original.resolvingSymlinksInPath().path)
  precondition(check(leaf, area: "documents") == nil && check(leaf, area: "other") == nil)
  precondition(check(leaf, time: 43) == nil && check(leaf, size: 8) == nil)
  try fm.createSymbolicLink(at: folder.appendingPathComponent("link.docx"), withDestinationURL: original)
  let scans = support.appendingPathComponent("Lingfer/ScanBooks")
  try fm.createSymbolicLink(at: scans, withDestinationURL: folder)
  precondition(check(leaf, area: "scans") == nil)
  precondition(check("link.docx") == nil && check("sub/../" + leaf) == nil)
  for name in [".private.docx", "x\u{202e}.docx", "cache.sqlite", "book.json","sub\\doc.docx", "sub:doc.docx"] {
    let file = folder.appendingPathComponent(name)
    try data.write(to: file)
    try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 42)], ofItemAtPath: file.path)
    precondition(check(name) == nil)
  }
  let remaining = try Data(contentsOf: original)
  precondition(remaining == data)
  print("iOS Foundation preserved original checks passed")
}
