import Foundation
import HybridKit

/// Every schema file in `shared/schemas`, its `local` and `ai` folders, one guard each, keyed by file name.
/// `$ref` between files resolves by file name, so `../enums.json#/$defs/uuid` finds `enums.json`.
enum Schemas {
  static func load(shared: URL) throws -> [String: SchemaGuard] {
    let domainURL = shared.appending(path: "schemas/workspace_fields.schema.json")
    var all: [String: JSONValue] = [:]
    for folder in ["schemas", "schemas/local", "schemas/ai"] {
      let dir = shared.appending(path: folder)
      let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
      for file in files where file.pathExtension == "json" && file != domainURL {
        if let data = try? Data(contentsOf: file), let value = try? JSONValue(data: data) { all[file.lastPathComponent] = value }
      }
    }
    if let bundled = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) {
      for file in bundled where ["workspace", "prefs", "consent", "payload_log"].contains(file.lastPathComponent.replacingOccurrences(of: ".schema.json", with: "")) {
        if let data = try? Data(contentsOf: file), let value = try? JSONValue(data: data) {
          let legacyResources = !AppInfo.isShell(shared: shared)
          if legacyResources || all[file.lastPathComponent] == nil { all[file.lastPathComponent] = value }
        }
      }
    }
    if let domain = try DomainFiles.read(domainURL, decode: JSONValue.init(data:)) {
      guard let schema = domain.objectValue,
            schema["properties"] == nil || schema["properties"]?.objectValue != nil else {
        throw DomainFiles.LoadError.invalid(file: domainURL.lastPathComponent, reason: "expected a properties object")
      }
      all[domainURL.lastPathComponent] = domain
      if let fields = schema["properties"]?.objectValue, !fields.isEmpty {
        let workspaceFile = "workspace.schema.json"
        guard var workspace = all[workspaceFile]?.objectValue else {
          throw DomainFiles.LoadError.invalid(file: domainURL.lastPathComponent, reason: "missing workspace schema")
        }
        let shellFields = workspace["properties"]?.objectValue ?? [:]
        workspace["properties"] = .object(try DomainFiles.merge(shellFields, fields, from: domainURL))
        // The app's required fields are required on the workspace too, as web and Android check them.
        let required = (workspace["required"]?.arrayValue ?? []) + (schema["required"]?.arrayValue ?? [])
        var seen = Set<JSONValue>()
        workspace["required"] = .array(required.filter { seen.insert($0).inserted })
        all[workspaceFile] = .object(workspace)
      }
    }
    let frozen = all
    // Schemas in `local/` and `ai/` name enums.json as "../enums.json"; a reference resolves by its file name.
    let resolve: @Sendable (String) -> JSONValue? = { frozen[URL(fileURLWithPath: $0).lastPathComponent] }
    return all.mapValues { SchemaGuard(schema: $0, resolve: resolve) }
  }
}

/// A JSON file in the owner's folder (`Application Support/local/`), kept out of phone backups. Each record
/// is checked against its schema before it is written, and a save writes the whole file atomically. Only after the
/// write does the screen say "Saved here".
final class LocalStore {
  enum StoreError: Error, Equatable {
    case schema(String, [String])
    case disk(String)
    /// The file is there but could not be read: nothing is written over it until it reads.
    case unreadable(String)
  }

  let url: URL
  private(set) var records: [String: JSONValue] = [:]
  private let guards: [String: SchemaGuard]
  /// The schema file of a kind. An app row's kind is its collection path (`things`, `shifts/<id>/revisions`).
  private let schemaOf: (String) -> String
  /// Set when the file is there but could not be read or is damaged. Saves are refused until `load()` reads it, so a
  /// damaged file is never written over with an empty store (found 18 Nov). Delete my data may still clear it.
  private(set) var loadError: String?

  init(file: String, folder: URL? = nil, guards: [String: SchemaGuard], schemaOf: @escaping (String) -> String = { "\($0).schema.json" }) {
    self.schemaOf = schemaOf
    let base = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "local")
    url = base.appending(path: file)
    self.guards = guards
    load()
  }

  /// Reads the file. No file yet is an empty store; a file that cannot be read keeps `loadError`.
  func load() {
    guard FileManager.default.fileExists(atPath: url.path) else {
      records = [:]
      loadError = nil
      return
    }
    do {
      guard let object = try JSONValue(data: Data(contentsOf: url)).objectValue else { throw StoreError.unreadable("not an object") }
      records = object
      loadError = nil
    } catch {
      loadError = String(describing: error)
      // A copy beside it first, so the damaged bytes survive whatever comes next. The first copy is kept.
      let copy = url.appendingPathExtension("damaged")
      if !FileManager.default.fileExists(atPath: copy.path) { try? FileManager.default.copyItem(at: url, to: copy) }
    }
  }

  func all<T: Decodable>(_ kind: String, as type: T.Type) -> [T] {
    records.filter { $0.key.hasPrefix(kind + "/") }.values.compactMap { decode($0, as: type) }
  }

  func get<T: Decodable>(_ kind: String, _ id: String, as type: T.Type) -> T? {
    records["\(kind)/\(id)"].flatMap { decode($0, as: type) }
  }

  /// Refuses a duplicate before writing the file.
  func insert(_ value: any Encodable, kind: String, id: String) throws -> Bool {
    guard records["\(kind)/\(id)"] == nil else { return false }
    try put([(kind, id, value)])
    return true
  }

  /// Checks every record against its schema, then writes them all in one file write.
  func put(_ items: [(kind: String, id: String, value: any Encodable)], removing: [(kind: String, id: String)] = []) throws {
    if let loadError { throw StoreError.unreadable(loadError) }
    var next = records
    for item in items {
      var json = try encode(item.value)
      if let guardFor = guards[schemaOf(item.kind)] {
        json = Self.withNulls(json, schema: guardFor.schema)
        let issues = guardFor.validate(json) + Self.conditionalIssues(json, schema: guardFor.schema, guardFor: guardFor)
        if !issues.isEmpty { throw StoreError.schema(item.kind, issues.map(\.description)) }
      }
      next["\(item.kind)/\(item.id)"] = json
    }
    for record in removing { next.removeValue(forKey: "\(record.kind)/\(record.id)") }
    try write(next)
    records = next
  }

  func remove(_ kind: String, _ id: String) throws {
    try remove([(kind, id)])
  }

  func remove(_ items: [(kind: String, id: String)]) throws {
    if let loadError { throw StoreError.unreadable(loadError) }
    var next = records
    for item in items { next.removeValue(forKey: "\(item.kind)/\(item.id)") }
    try write(next)
    records = next
  }

  /// Checks one record against its shared schema and writes nothing: a saved copy is checked before any of it lands.
  func passes(_ schema: String, _ json: JSONValue) -> Bool {
    guard let g = guards[schema] else { return false }
    let v = Self.withNulls(json, schema: g.schema)
    return (g.validate(v) + Self.conditionalIssues(v, schema: g.schema, guardFor: g)).isEmpty
  }

  /// One record as it came (an account copy), checked like any put.
  func put(json value: JSONValue, kind: String, id: String) throws {
    if let loadError { throw StoreError.unreadable(loadError) }
    var json = value
    if let g = guards[schemaOf(kind)] {
      json = Self.withNulls(json, schema: g.schema)
      let issues = g.validate(json) + Self.conditionalIssues(json, schema: g.schema, guardFor: g)
      if !issues.isEmpty { throw StoreError.schema(kind, issues.map(\.description)) }
    }
    var next = records
    next["\(kind)/\(id)"] = json
    try write(next)
    records = next
  }

  /// Opening an older list or a pull: every record of these kinds (and the rows nested under them) goes and the new ones
  /// come in, each checked, in one file write.
  func replace(kinds: [String], with items: [(kind: String, id: String, value: JSONValue)]) throws {
    if let loadError { throw StoreError.unreadable(loadError) }
    var next = records.filter { r in !kinds.contains { r.key.hasPrefix($0 + "/") } }
    for item in items {
      var json = item.value
      if let g = guards[schemaOf(item.kind)] {
        json = Self.withNulls(json, schema: g.schema)
        let issues = g.validate(json) + Self.conditionalIssues(json, schema: g.schema, guardFor: g)
        if !issues.isEmpty { throw StoreError.schema(item.kind, issues.map(\.description)) }
      }
      next["\(item.kind)/\(item.id)"] = json
    }
    try write(next)
    records = next
  }

  /// Delete my data: the file and any damaged copy of it go.
  func clear() throws {
    loadError = nil
    records = [:]
    for file in [url, url.appendingPathExtension("damaged")] where FileManager.default.fileExists(atPath: file.path) {
      try FileManager.default.removeItem(at: file)
    }
  }

  /// The schemas list every nullable field under `required`, and Swift leaves a nil out; a missing key becomes null.
  static func withNulls(_ value: JSONValue, schema: JSONValue) -> JSONValue {
    guard case var .object(o) = value, let required = schema["required"]?.arrayValue else { return value }
    for key in required.compactMap(\.stringValue) where o[key] == nil { o[key] = .null }
    return .object(o)
  }

  /// Evaluates conditional rules alongside the kit schema guard.
  static func conditionalIssues(_ value: JSONValue, schema: JSONValue, guardFor: SchemaGuard) -> [SchemaIssue] {
    guard let all = schema["allOf"]?.arrayValue else { return [] }
    var out: [SchemaIssue] = []
    for rule in all {
      guard let cond = rule["if"], let then = rule["then"] else { continue }
      let matches = SchemaGuard(schema: cond, resolve: guardFor.resolve).validate(value).isEmpty
      if !matches { continue }
      out += SchemaGuard(schema: then, resolve: guardFor.resolve).validate(value)
    }
    return out
  }

  private func write(_ next: [String: JSONValue]) throws {
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      var folder = url.deletingLastPathComponent()
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try folder.setResourceValues(values)
      try Data(JSONValue.object(next).serialized().utf8).write(to: url, options: [.atomic, .completeFileProtection])
    } catch {
      throw StoreError.disk(String(describing: error))
    }
  }

  private func encode(_ value: any Encodable) throws -> JSONValue {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return try JSONValue(data: encoder.encode(value))
  }

  private func decode<T: Decodable>(_ value: JSONValue, as type: T.Type) -> T? {
    try? JSONDecoder().decode(type, from: Data(value.serialized().utf8))
  }
}
