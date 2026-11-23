import Foundation
import HybridKit

nonisolated enum DomainFiles {
  enum LoadError: LocalizedError {
    case duplicate(key: String, file: String)
    case invalid(file: String, reason: String)

    var errorDescription: String? {
      switch self {
      case let .duplicate(key, file): "\(file): duplicate-key=\(key)"
      case let .invalid(file, reason): "\(file): \(reason)"
      }
    }
  }

  static func read<Value>(_ url: URL, decode: (Data) throws -> Value) throws -> Value? {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch CocoaError.fileReadNoSuchFile {
      // Missing domain files act like empty files so a new app can launch before adding them.
      return nil
    } catch {
      throw LoadError.invalid(file: url.lastPathComponent, reason: error.localizedDescription)
    }
    do {
      return try decode(data)
    } catch {
      throw LoadError.invalid(file: url.lastPathComponent, reason: error.localizedDescription)
    }
  }

  static func merge<Value>(_ shell: [String: Value], _ domain: [String: Value], from url: URL) throws -> [String: Value] {
    if let key = domain.keys.sorted().first(where: { shell[$0] != nil }) {
      throw LoadError.duplicate(key: key, file: url.lastPathComponent)
    }
    return shell.merging(domain) { shell, _ in shell }
  }

  /// The app's collections table (`tables/collections.domain.json`) and device only fields (`tables/device_only.json`),
  /// as web and Android check them, plus every named schema loaded. Missing files act like the shell's `{}` and `[]`.
  static func syncTable(shared: URL, guards: [String: SchemaGuard]) throws -> SyncTable {
    let tableURL = shared.appending(path: "tables/collections.domain.json")
    let table = try read(tableURL, decode: JSONValue.init(data:)) ?? .object([:])
    let fields = try read(shared.appending(path: "tables/device_only.json"), decode: JSONValue.init(data:)) ?? .array([])
    let checked: SyncTable
    do {
      checked = try SyncTable(table: table, deviceOnly: fields)
    } catch {
      throw LoadError.invalid(file: tableURL.lastPathComponent, reason: error.localizedDescription)
    }
    for name in checked.collections.keys.sorted() {
      let schema = checked.collections[name]!.schema
      guard guards[URL(fileURLWithPath: schema).lastPathComponent] != nil else {
        throw LoadError.invalid(file: tableURL.lastPathComponent, reason: "\(name): missing schema \(schema)")  // words-ok: a launch error for logs
      }
    }
    return checked
  }

  static func loadForLaunch<Value>(_ load: () throws -> Value) -> Value {
    do {
      return try load()
    } catch {
      fatalError(error.localizedDescription)
    }
  }
}
