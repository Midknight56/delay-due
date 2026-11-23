import Foundation
import HybridKit

enum Exporter {
  static let format = "delay-due-copy"
  static let maxBytes = 200 * 1024 * 1024

  static func read(_ url: URL) throws -> JSONValue {
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    guard try file.seekToEnd() <= UInt64(maxBytes) else { throw AppModel.RestoreFailure.tooBig }
    try file.seek(toOffset: 0)
    let data = try file.read(upToCount: maxBytes + 1) ?? Data()
    guard data.count <= maxBytes else { throw AppModel.RestoreFailure.tooBig }
    return try JSONValue(data: data)
  }

  static func write(_ copy: JSONValue, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(copy.serialized().utf8).write(to: url, options: [.atomic, .completeFileProtection])
  }
}

extension AppModel {
  func copyJSON() -> JSONValue? {
    guard let record = store.records["workspace/\(Self.workspaceId)"], validWorkspace(record) else { return nil }
    return .object([
      "format": .string(Exporter.format), "version": .number(1),
      "app_version": .string(AppInfo.version), "made_on": .string(today()),
      "workspace": record,
    ])
  }

  func makeArchive() -> URL? {
    act("archive", ["action": "save"], {
      guard let copy = copyJSON() else { return nil }
      let url = exportFolder.appending(path: "delay-due-\(today()).json")
      do { try Exporter.write(copy, to: url); return url } catch { return nil }
    }) { $0 == nil ? "failed" : "success" }
  }
}
