import Foundation
import HybridKit

extension AppModel {
  enum RestoreFailure: Error, Equatable { case bad, tooBig }

  enum RestoreResult: Equatable {
    case ready(key: String, madeOn: String, name: String, count: Int)
    case failed(RestoreFailure)
  }

  struct OlderWorkspace: Identifiable, Equatable {
    let key: String
    let date: String
    let name: String
    /// Records in the copy, as web counts them: the workspace is the shell's one record.
    let count: Int
    var id: String { key }
  }

  func validWorkspace(_ record: JSONValue) -> Bool {
    record["id"]?.stringValue == Self.workspaceId && store.passes("workspace.schema.json", record)
  }

  func restore(from url: URL) -> RestoreResult {
    log("restore_start")
    var ok = false
    defer { log("restore_end", ["ok": .word(ok ? "1" : "0")]) }
    do {
      let copy = try Exporter.read(url)
      guard let record = workspaceRecord(in: copy), let key = keepOlder(copy) else { return .failed(.bad) }
      ok = true
      return .ready(key: key, madeOn: copy["made_on"]?.stringValue ?? "", name: record["name"]?.stringValue ?? "",
                    count: Self.recordCount(in: copy))
    } catch let error as RestoreFailure {
      return .failed(error)
    } catch {
      return .failed(.bad)
    }
  }

  static func recordCount(in copy: JSONValue) -> Int { copy["workspace"] == nil ? 0 : 1 }

  private func workspaceRecord(in copy: JSONValue) -> JSONValue? {
    guard copy["format"] == .string(Exporter.format), copy["version"] == .number(1),
          let record = copy["workspace"], validWorkspace(record) else { return nil }
    return record
  }

  func keepOlder(_ copy: JSONValue) -> String? {
    guard workspaceRecord(in: copy) != nil, case var .object(value) = copy else { return nil }
    value["kept_on"] = .string(Dates.stamp())
    let key = "\(Dates.newId()).json"
    do {
      try Exporter.write(.object(value), to: archiveFolder.appending(path: key))
      return key
    } catch {
      return nil
    }
  }

  func discardOlder(_ key: String) {
    guard let url = olderURL(key) else { return }
    try? FileManager.default.removeItem(at: url)
  }

  private func olderURL(_ key: String) -> URL? {
    guard key.hasSuffix(".json"), UUID(uuidString: String(key.dropLast(5))) != nil else { return nil }
    return archiveFolder.appending(path: key)
  }

  func olderWorkspaces() -> [OlderWorkspace] {
    let keys = (try? FileManager.default.contentsOfDirectory(atPath: archiveFolder.path)) ?? []
    return keys.compactMap { key -> OlderWorkspace? in
      guard let url = olderURL(key), let copy = try? Exporter.read(url),
            let record = workspaceRecord(in: copy), let name = record["name"]?.stringValue else { return nil }
      return OlderWorkspace(key: key, date: copy["kept_on"]?.stringValue ?? copy["made_on"]?.stringValue ?? "", name: name,
                            count: Self.recordCount(in: copy))
    }
    .sorted { ($0.date, $0.key) > ($1.date, $1.key) }
  }

  func openOlderWorkspace(_ key: String) -> Bool {
    guard !accountSwitching, !deletingData, let url = olderURL(key), let copy = try? Exporter.read(url),
          case var .object(record)? = workspaceRecord(in: copy) else { return false }

    var saved: String?
    if let workspace {
      guard let current = copyJSON(), let kept = keepOlder(current) else { return false }
      saved = kept
      record["created_at"] = .string(workspace.createdAt)
      record["revision"] = .number(Double(workspace.revision + 1))
    }
    record["updated_at"] = .string(Dates.stamp())

    do {
      try store.put(json: .object(record), kind: "workspace", id: Self.workspaceId)
    } catch {
      if let saved { discardOlder(saved) }
      lastError = String(describing: error)
      return false
    }
    discardOlder(key)
    reload()
    journalSync(put: [("workspace", Self.workspaceId)], remove: [])
    return true
  }
}
