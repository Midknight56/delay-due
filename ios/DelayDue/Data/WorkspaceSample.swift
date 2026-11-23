#if DEBUG
import Foundation
import HybridKit

/// shared/fixtures/workspace_fields.sample.json: one valid set of the app's own workspace fields ({} in the shell).
/// Every workspace a test makes or reads back carries it, so an app whose schema requires fields still passes.
enum WorkspaceSample {
  enum LoadError: Error, Equatable { case shellField(String) }

  static let shellKeys: Set<String> = ["id", "name", "schema_version", "revision", "created_at", "updated_at"]
  static let fields: [String: JSONValue] = (try? load(shared: AppInfo.sharedURL)) ?? [:]

  static func load(shared: URL) throws -> [String: JSONValue] {
    let url = shared.appending(path: "fixtures/workspace_fields.sample.json")
    guard let data = try? Data(contentsOf: url) else { return [:] }
    let object = try JSONValue(data: data).objectValue ?? [:]
    if let key = object.keys.sorted().first(where: shellKeys.contains) { throw LoadError.shellField(key) }
    return object
  }

  /// A workspace record for a test, the shell fields plus the sample.
  static func record(_ shell: [String: JSONValue]) -> JSONValue {
    .object(shell.merging(fields) { shell, _ in shell })
  }
}
#endif
