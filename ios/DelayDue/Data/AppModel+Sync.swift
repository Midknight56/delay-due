import Foundation
import HybridKit
import HybridKitFirebase

/// The sync switch as the kit's sync engine reads it, from any thread.
nonisolated final class SyncFlag: @unchecked Sendable {
  private let lock = NSLock()
  private var on = false
  var isOn: Bool { lock.withLock { on } }
  func set(_ value: Bool) { lock.withLock { on = value } }
}

/// Writes workspace changes to the journal before the next sync.
extension AppModel {
  static let syncKinds = ["workspace": "workspace.schema.json"]

  /// The account walk for Delete my data: the workspaces with jobs and every app collection, nested ones one level down.
  var syncCollections: [SyncCollection] { syncTable.syncCollections }

  /// The schema of each journal kind: the workspace, and each app collection by its name.
  static func syncSchemas(_ guards: [String: SchemaGuard], table: SyncTable = .empty) -> [String: SchemaGuard] {
    var out = syncKinds.compactMapValues { guards[$0] }
    for (name, c) in table.collections { out[name] = guards[URL(fileURLWithPath: c.schema).lastPathComponent] }
    return out
  }

  /// The schema file of a local store kind: an app row's kind is its collection path, named by its last collection.
  static func schemaOf(_ table: SyncTable) -> (String) -> String {
    { kind in
      let name = String(kind.split(separator: "/").last ?? "")
      guard kind.split(separator: "/").count % 2 == 1, let c = table.collections[name] else { return "\(kind).schema.json" }
      return URL(fileURLWithPath: c.schema).lastPathComponent
    }
  }

  /// The journal path of a local store row: `workspaces/<id>` for the workspace, the table path for an app row.
  func cloudPath(kind: String, id: String) -> String? {
    if kind == "workspace" { return "workspaces/\(id)" }
    let path = "\(Self.workspacePath)/\(kind)/\(id)"
    if case .app? = syncTable.target(path) { return path }
    return nil
  }

  /// The local store row of a journal path, the other way round.
  func storeRow(_ path: String) -> (kind: String, id: String)? {
    switch syncTable.target(path) {
    case let .workspace(id)?: return ("workspace", id)
    case let .app(_, id)?:
      guard path.hasPrefix(Self.workspacePath + "/") else { return nil }
      let rest = path.dropFirst(Self.workspacePath.count + 1)
      return (String(rest.dropLast(id.count + 1)), id)
    default: return nil
    }
  }

  /// The journal kind of a path: `workspace`, or the app collection that names its schema.
  func syncKind(_ path: String) -> String? {
    switch syncTable.target(path) {
    case .workspace?: "workspace"
    case let .app(collection, _)?: collection
    default: nil
    }
  }

  /// Only the fields the shared schema names (Android `CloudShape.shape`), each required one present (null when unset).
  /// An app row also leaves its device only fields behind and carries its derived fields as null.
  func cloudShape(path: String, _ record: JSONValue) -> JSONValue {
    let schemaFile: String? = switch syncTable.target(path) {
    case .workspace?: Self.syncKinds["workspace"]
    case let .app(collection, _)?: syncTable.collections[collection].map { URL(fileURLWithPath: $0.schema).lastPathComponent }
    default: nil
    }
    guard let schema = schemaFile.flatMap({ guards[$0]?.schema }), case let .object(o) = record else { return record }
    let props = Set(schema["properties"]?.objectValue?.keys.map { $0 } ?? [])
    let shaped = LocalStore.withNulls(.object(o.filter { props.contains($0.key) }), schema: schema)
    return syncTable.cloudBody(path, shaped) ?? shaped
  }

  /// The same by local store kind, the record's own id naming the row.
  func cloudShape(kind: String, _ record: JSONValue) -> JSONValue {
    guard let id = record["id"]?.stringValue, let path = cloudPath(kind: kind, id: id) else { return record }
    return cloudShape(path: path, record)
  }

  /// A cloud copy the table and its schema accept (Android and web refuse the rest).
  func acceptsCloud(_ path: String, _ record: JSONValue?) -> Bool {
    guard syncTable.refusal(path, record) == nil else { return false }
    guard let record, let row = storeRow(path) else { return record == nil }
    return row.kind == "workspace" ? validWorkspace(record) : store.passes(Self.schemaOf(syncTable)(row.kind), record)
  }

  /// Pulled app rows as local store rows: each keeps this phone's device only fields, then the app hook fills its derived
  /// fields from the whole set. Rows the table or their schema refuse are left out.
  func pulledRows(_ tree: [String: JSONValue]) -> [(kind: String, id: String, value: JSONValue)] {
    var rows: [String: JSONValue] = [:]
    for (path, record) in tree where acceptsCloud(path, record) {
      guard let row = storeRow(path), row.kind != "workspace", case var .object(o) = record else { continue }
      for (key, value) in syncTable.localFields(store.records["\(row.kind)/\(row.id)"]) { o[key] = value }
      rows[path] = .object(o)
    }
    return rows.keys.sorted().compactMap { path in
      guard let row = storeRow(path) else { return nil }
      return (row.kind, row.id, filled(path, rows[path]!, rows))
    }
  }

  /// The row with its derived fields worked out again by the app hook (only those fields change).
  func filled(_ path: String, _ record: JSONValue, _ rows: [String: JSONValue]) -> JSONValue {
    guard case let .app(collection, _)? = syncTable.target(path), let derived = syncTable.collections[collection]?.derived,
          !derived.isEmpty, let fillDerived, case var .object(o) = record, case let .object(f) = fillDerived(path, record, rows) else {
      return record
    }
    for name in derived where f[name] != nil { o[name] = f[name] }
    return .object(o)
  }

  /// Every app row of the workspace by its journal path, for the app hook.
  func appRows() -> [String: JSONValue] {
    var out: [String: JSONValue] = [:]
    for (key, value) in store.records {
      let parts = key.split(separator: "/")
      guard parts.count >= 2 else { continue }
      let path = "\(Self.workspacePath)/\(key)"
      if case .app? = syncTable.target(path) { out[path] = value }
    }
    return out
  }

  /// Called by `commit` after the phone save: each synced record put or removed goes in the journal, in order, under its
  /// full path.
  func journalSync(put: [(kind: String, id: String)], remove: [(kind: String, id: String)]) {
    var changes: [(path: String, kind: String, after: JSONValue?)] = []
    for p in put {
      guard let path = cloudPath(kind: p.kind, id: p.id), let kind = syncKind(path),
            let record = store.records["\(p.kind)/\(p.id)"] else { continue }
      changes.append((path, kind, cloudShape(path: path, record)))
    }
    for r in remove {
      guard let path = cloudPath(kind: r.kind, id: r.id), let kind = syncKind(path) else { continue }
      changes.append((path, kind, nil))
    }
    guard !changes.isEmpty else { return }
    // The chip counts what waits even with no account yet (as Android's unsynced list).
    syncWaiting += changes.count
    guard let accountSync else { return }
    // One chain, so the journal keeps the order the saves were made in.
    let before = syncChain
    // The owner the save was made under: a switch that runs first sends these to that owner's own folder (R26).
    let owner = defaults.string(forKey: Self.ownerKey)
    syncChain = Task {
      await before?.value
      if let owner, owner != defaults.string(forKey: Self.ownerKey) {
        let parked = FileSyncJournal(url: ownerFolder(owner).appending(path: "sync-journal.json"))
        for c in changes { try? await parked.add(SyncChange(id: UUID().uuidString.lowercased(), path: c.path, kind: c.kind, after: c.after)) }
        return
      }
      for c in changes { try? await accountSync.record(path: c.path, kind: c.kind, after: c.after) }
    }
    if consent.syncOn { Task { await syncAccount() } }
  }

  /// Sends what waits (after a quiet sign in), then reads back the waiting count and the problems. Runs on the same
  /// chain as the journal writes, so two runs never overlap and a run sees every save made before it.
  func syncAccount() async {
    guard let accountSync, !accountSwitching, !deletingData else { return }
    let before = syncChain
    let run = Task {
      await before?.value
      guard !accountSwitching, !deletingData else { return }
      // R26 and R43: another account on this phone (or a new one after the old was deleted) never gets the last
      // owner's workspace or its waiting writes.
      if let uid = await accountSync.signedInUid(), !(await adoptOwner(uid)) { return }
      if let report = try? await accountSync.syncNow() {
        if report.skipped == nil { signedIn = true }
        if report.skipped == "sign_in" { signedIn = false }
      }
      await refreshWaiting()
    }
    syncChain = run
    await run.value
  }

  /// A synced workspace with no signal: the delete card offers only the local copy (`delete.local_only`) and says
  /// `delete.needs_signal` (Android `DeleteCard`, HW-IOS-GAPS 3.4).
  var deleteNeedsSignal: Bool { consent.syncOn && accountSync != nil && signedIn && !online }

  /// Delete my data (16.A4). With sync on and an account, the account copy goes first, in the order web and Android use
  /// (the deletion marker once, then every record, then the sign in); only then the phone copy. False when the account
  /// part stopped or there is no signal: the workspace and the sign in stay, and Try again runs it again from the top.
  /// `withCloud: false` is the no signal choice: only this iPhone's copy goes, the account copy stays.
  func deleteMyData(withCloud: Bool = true) async -> Bool {
    if withCloud, consent.syncOn, let accountSync {
      guard online else {
        lastError = S.t("delete.needs_signal")
        return false
      }
      await syncChain?.value
      guard (try? await accountSync.deleteAccountData(syncCollections)) == true else {
        lastError = S.t("delete.failed")
        return false
      }
      signedIn = false
    }
    await deleteAllData()
    return true
  }
}
