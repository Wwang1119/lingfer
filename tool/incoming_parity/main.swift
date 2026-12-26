import Foundation

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
try fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }
let temp = root.appendingPathComponent("cache", isDirectory: true)
let folder = temp.appendingPathComponent("incoming_imports", isDirectory: true)
let documents = root.appendingPathComponent("Documents", isDirectory: true)
let inbox = documents.appendingPathComponent("Inbox", isDirectory: true)
try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
let userDir = root.appendingPathComponent("Elsewhere/Documents/Inbox", isDirectory: true)
try fm.createDirectory(at: userDir, withIntermediateDirectories: true)

func source(_ name: String, _ data: Data, in parent: URL = userDir) throws -> URL {
  let url = parent.appendingPathComponent(name)
  try data.write(to: url)
  return url
}

let text = Data("Chapter 1\nA sentence.".utf8)
let zip = Data([80, 75, 3, 4]) + Data("mimetypeapplication/epub+zip".utf8)
let cases = [
  (String(repeating: "夜", count: 80) + ".txt", text, ".txt"),
  ("paper.v2.dat", Data(" \n%PDF-1.7\n".utf8), ".pdf"),
  ("utf16le.txt", "\u{FEFF}Chapter 1\n语渡".data(using: .utf16LittleEndian)!, ".txt"),
  ("utf16be.txt", "\u{FEFF}Chapter 1\n语渡".data(using: .utf16BigEndian)!, ".txt"),
  ("manual.txt", Data("A passage about %PDF-1.7 headers".utf8), ".txt"),
  ("book.epub", zip, ".epub")
]
for (name, data, ext) in cases {
  let url = try source(name, data)
  let result = IncomingDocument.stage(url, baseDirectory: temp)
  precondition(result["extension"] as? String == ext)
  precondition(result["displayName"] as? String == IncomingDocument.stripKnownExtension(name))
  let staged = URL(fileURLWithPath: result["path"] as! String)
  let copy = try Data(contentsOf: staged)
  precondition(staged.lastPathComponent.count < 50 && copy == data)
  precondition(fm.fileExists(atPath: url.path))
  try fm.removeItem(at: staged)
}

let outside = try source("user.txt", text)
let inside = try source("copy.txt", text, in: inbox)
precondition(!IncomingDocument.isManagedInboxCopy(outside, documents: documents))
precondition(IncomingDocument.isManagedInboxCopy(inside, documents: documents))
let link = inbox.appendingPathComponent("link.txt")
try fm.createSymbolicLink(at: link, withDestinationURL: outside)
let invalid = try source("binary.txt", Data([0, 1, 2]))
let utf32 = try source("utf32.txt", Data([0xff, 0xfe, 0, 0, 65, 0, 0, 0]))
let truncated = try source("truncated.txt", Data([0xfe, 0xff, 65]))
let empty = try source("empty.txt", Data())
for (url, error) in [
  (link, "read_failed"), (invalid, "unsupported_format"), (empty, "read_failed"),
  (inbox, "read_failed"), (utf32, "unsupported_format"), (truncated, "unsupported_format")
] {
  precondition(IncomingDocument.stage(url, baseDirectory: temp)["error"] as? String == error)
  precondition(fm.fileExists(atPath: url.path))
}
precondition(IncomingDocument.stage(inside, baseDirectory: temp, limit: 5)["error"] as? String == "file_too_large")
let leftovers = try fm.contentsOfDirectory(atPath: folder.path)
precondition(leftovers.isEmpty)
print("iOS Foundation staging checks passed")
try checkLegacyCopy(root)
