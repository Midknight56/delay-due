import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

final class RecordingAccount: AccountRemote, @unchecked Sendable {
  struct Op { var path: String; var op: String; var data: JSONValue? }
  let inner = FakeAccountRemote(uid: "uid-test")
  private let lock = NSLock()
  private var opsValue: [Op] = []
  var ops: [Op] { lock.withLock { opsValue } }
  private func note(_ op: Op) { lock.withLock { opsValue.append(op) } }

  func signInQuietly() async -> AccountSignIn { await inner.signInQuietly() }
  func write(_ path: String, _ data: JSONValue) async -> RemoteWrite {
    let r = await inner.write(path, data)
    if r == .ok { note(Op(path: path, op: "set", data: data)) }
    return r
  }
  func delete(_ path: String) async -> RemoteWrite {
    let r = await inner.delete(path)
    if r == .ok { note(Op(path: path, op: "delete", data: nil)) }
    return r
  }
  func read(_ path: String) async throws -> JSONValue? { try await inner.read(path) }
  func documents(_ collection: String) async throws -> [RemoteDocument] { try await inner.documents(collection) }
  func markDeletion(_ path: String) async -> RemoteWrite {
    let r = await inner.markDeletion(path)
    if r == .ok { note(Op(path: path, op: "set", data: .object(["schema_version": .number(1), "started_at": .object(["$serverTimestamp": .bool(true)])]))) }
    return r
  }
  func refreshSession() async { await inner.refreshSession() }
  func deleteUser() async -> Bool { await inner.deleteUser() }
}

@MainActor
struct SyncWire {
  let account = RecordingAccount()
  let fixture = WorkspaceFixture()
  let app: AppModel
  var fake: FakeAccountRemote { account.inner }
  static let workspacePath = "users/uid-test/workspaces/\(AppModel.workspaceId)"

  init(syncOn: Bool = true, workspace: Bool = true) {
    app = fixture.makeApp(account: account)
    if syncOn { app.setSync(true) }
    if workspace { #expect(app.startTestWorkspace(name: "Studio")) }
  }

  @discardableResult
  func rename(_ name: String) -> Workspace {
    var next = app.workspace!
    next.name = name
    next.revision += 1
    next.updatedAt = Dates.stamp()
    #expect(app.commit([("workspace", next.id, next)]))
    return next
  }
}

@MainActor
struct AccountSyncWireTests {
  @Test func withSyncOnTheWorkspaceReachesTheAccount() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let record = try #require(wire.fake.stored[SyncWire.workspacePath])
    #expect(record["name"] == .string("Studio"))
    #expect(record["id"] == .string(AppModel.workspaceId))
    #expect(wire.app.signedIn)
    #expect(wire.app.pendingSync == 0)
    #expect(wire.app.syncWords == S.t("chip.synced"))
  }

  @Test func withSyncOffNothingGoesUpUntilItIsTurnedOn() async {
    let wire = SyncWire(syncOn: false)
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    #expect(wire.account.ops.isEmpty)
    #expect(wire.app.syncWords == S.t("chip.saved_here"))
    wire.app.setSync(true)
    await wire.app.syncAccount()
    #expect(wire.fake.stored[SyncWire.workspacePath]?["name"] == .string("Studio"))
  }

  @Test func eachRecordGoesUpCutToItsSchema() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let record = try #require(wire.fake.stored[SyncWire.workspacePath])
    let fields = try #require(record.objectValue)
    #expect(Set(fields.keys) == WorkspaceSample.shellKeys.union(WorkspaceSample.fields.keys))
    #expect(wire.app.store.passes("workspace.schema.json", record))
  }

  @Test func anUpdateStepsTheRevision() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let revision = try #require(wire.fake.stored[SyncWire.workspacePath]?["revision"]?.numberValue)
    wire.rename("New studio")
    await wire.app.syncAccount()
    #expect(wire.fake.stored[SyncWire.workspacePath]?["name"] == .string("New studio"))
    #expect(wire.fake.stored[SyncWire.workspacePath]?["revision"] == .number(revision + 1))
  }

  @Test func anOpenedOlderWorkspaceSyncs() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    await wire.app.syncAccount()
    let copy = try #require(wire.app.makeArchive())
    guard case let .ready(key, _, _, _) = wire.app.restore(from: copy) else {
      Issue.record("Workspace copy could not be restored")
      return
    }
    wire.rename("New studio")
    await wire.app.syncAccount()
    try #require(wire.app.openOlderWorkspace(key))
    await wire.app.syncAccount()
    #expect(wire.fake.stored[SyncWire.workspacePath]?["name"] == .string("Studio"))
    #expect(wire.fake.stored[SyncWire.workspacePath]?["revision"] == .number(3))
  }

  @Test func withNoSignalItWaitsAndGoesUpWhenTheSignalComesBack() async {
    let w = SyncWire()
    w.fake.set(online: false)
    await w.app.syncAccount()
    #expect(w.fake.stored.isEmpty)
    #expect(w.app.pendingSync > 0, "the chip counts what waits")
    w.fake.set(online: true)
    await w.app.syncAccount()
    #expect(w.app.pendingSync == 0)
    #expect(w.fake.stored[SyncWire.workspacePath] != nil)
  }

  @Test func withNoSignalASyncedWorkspaceOffersOnlyTheLocalCopy() async {
    let w = SyncWire()
    await w.app.syncAccount()
    #expect(w.app.deleteNeedsSignal == false, "with signal the cloud delete is offered")
    w.app.setOnline(false)
    #expect(w.app.deleteNeedsSignal, "no signal: only Delete local copy")
    #expect(await w.app.deleteMyData() == false, "the cloud delete needs a connection")
    #expect(w.app.lastError == S.t("delete.needs_signal"))
    #expect(await w.app.deleteMyData(withCloud: false))
    #expect(w.app.workspace == nil, "the phone copy went")
    #expect(w.fake.stored[SyncWire.workspacePath] != nil, "the account copy stays")
    #expect(w.fake.userDeleted == false)
  }

  @Test func withSyncOffTheDeleteNeverAsksForSignal() {
    let w = SyncWire(syncOn: false)
    w.app.setOnline(false)
    #expect(w.app.deleteNeedsSignal == false)
  }

  @Test func deleteMyDataEmptiesTheAccountMarkerFirstThenThePhone() async {
    let w = SyncWire()
    await w.app.syncAccount()
    #expect(await w.app.deleteMyData())
    let log = w.fake.log
    #expect(log.first { !$0.hasPrefix("set ") } == "marker users/uid-test/deletion/marker", "the marker before any delete")
    #expect(w.fake.stored.keys.filter { $0.contains("/workspaces/") }.isEmpty, "no workspace record left")
    #expect(w.fake.userDeleted)
    #expect(w.app.workspace == nil, "the phone copy went after")
  }

  @Test func aStoppedAccountDeleteKeepsTheWorkspaceAndSaysSo() async {
    let w = SyncWire()
    await w.app.syncAccount()
    w.fake.refuseMarker(2)
    #expect(await w.app.deleteMyData() == false)
    #expect(w.app.workspace != nil, "the workspace stays")
    #expect(w.app.lastError == S.t("delete.failed"))
    #expect(w.fake.stored[SyncWire.workspacePath] != nil, "nothing in the account was deleted")
    #expect(w.fake.userDeleted == false)
    // Try again finishes.
    #expect(await w.app.deleteMyData())
    #expect(w.app.workspace == nil)
  }

  @Test func withSyncOffDeleteMyDataIsThePhoneOnly() async {
    let w = SyncWire(syncOn: false)
    #expect(await w.app.deleteMyData())
    #expect(w.fake.log.isEmpty, "nothing sent to the account")
    #expect(w.app.workspace == nil)
  }
}

/// DOMAIN-SYNC on iOS: the app's own rows sync from `collections.domain.json`, as on web and Android.
@MainActor
struct DomainWire {
  let account = RecordingAccount()
  let fixture = WorkspaceFixture()
  let app: AppModel
  var fake: FakeAccountRemote { account.inner }
  static let ws = "users/uid-test/workspaces/\(AppModel.workspaceId)"

  init(syncOn: Bool = true) throws {
    app = fixture.makeApp(account: account, shared: try fixture.makeDomainShared())
    if syncOn { app.setSync(true) }
    #expect(app.startTestWorkspace(name: "Studio"))
  }
}

@MainActor
struct DomainSyncWireTests {
  @Test func appRowsGoUpUnderTheirTablePathsWithDerivedNullAndNoDeviceOnlyField() async throws {
    let w = try DomainWire()
    defer { w.fixture.cleanUp() }
    #expect(w.app.commit([("things", "abc_123", DomainRow.thing("abc_123", photo: "p1")),
                          ("bills", "b1", DomainRow.bill("b1", total: 150, split: 61)),
                          ("things/abc_123/revisions", "r1", DomainRow.thing("r1"))]))
    await w.app.syncAccount()
    let stored = w.fake.stored
    let thing = try #require(stored["\(DomainWire.ws)/things/abc_123"])
    #expect(thing["photo_local_id"] == nil)
    #expect(stored["\(DomainWire.ws)/bills/b1"]?["split"] == .null)
    #expect(stored["\(DomainWire.ws)/things/abc_123/revisions/r1"] != nil)
    #expect(!w.account.ops.contains { $0.data?.serialized().contains("photo_local_id") == true })
    #expect(w.app.store.records["things/abc_123"]?["photo_local_id"] == .string("p1"), "the phone keeps its own field")
    #expect(w.app.store.records["bills/b1"]?["split"] == .number(61), "the phone keeps its worked out field")
    #expect(w.app.syncWaiting == 0)
  }

  @Test func twoParentsMayUseTheSameChildId() async throws {
    let w = try DomainWire()
    defer { w.fixture.cleanUp() }
    var other = DomainRow.thing("r1")
    other.name = "Lamp"
    #expect(w.app.commit([("things", "t1", DomainRow.thing("t1")), ("bills", "b1", DomainRow.bill("b1", total: 9)),
                          ("things/t1/revisions", "r1", DomainRow.thing("r1")), ("bills/b1/revisions", "r1", other)]))
    #expect(w.app.store.records["things/t1/revisions/r1"]?["name"] == .string("Kettle"))
    #expect(w.app.store.records["bills/b1/revisions/r1"]?["name"] == .string("Lamp"))
    await w.app.syncAccount()
    #expect(w.fake.stored["\(DomainWire.ws)/things/t1/revisions/r1"]?["name"] == .string("Kettle"))
    #expect(w.fake.stored["\(DomainWire.ws)/bills/b1/revisions/r1"]?["name"] == .string("Lamp"))
  }

  @Test func aBadTableStopsTheLoadAndNamesTheProblem() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    for (table, word) in [(#"{"things":{"schema":"nope.schema.json"}}"#, "nope.schema.json"),
                          (#"{"jobs":{"schema":"thing.schema.json"}}"#, "jobs"),
                          (#"{"things":{"schema":"thing.schema.json","derived":["photo_local_id"]}}"#, "things")] {
      let shared = try fixture.makeDomainShared(table: table)
      let guards = try Schemas.load(shared: shared)
      #expect(throws: (any Error).self, "\(table)") { try DomainFiles.syncTable(shared: shared, guards: guards) }
      do { _ = try DomainFiles.syncTable(shared: shared, guards: guards) } catch {
        #expect(error.localizedDescription.contains(word), "\(error.localizedDescription)")
      }
    }
    let empty = try DomainFiles.syncTable(shared: Rig.sharedURL, guards: try Schemas.load(shared: Rig.sharedURL))
    if AppInfo.isShell(shared: Rig.sharedURL) {
      #expect(empty == .empty, "the shell's own empty table")
    } else {
      #expect(!empty.collections.isEmpty, "an app's own table")
    }
  }

  /// "Use account version" on an app row: the cloud copy lands with the derived field worked out again by the app hook
  /// and this phone's device only field kept. A cloud copy that holds a derived value is refused.
  @Test func takingTheAccountCopyRefillsDerivedFieldsAndKeepsDeviceOnlyFields() async throws {
    let w = try DomainWire()
    defer { w.fixture.cleanUp() }
    w.app.fillDerived = { _, record, _ in
      guard case var .object(o) = record, let total = o["total"]?.numberValue else { return record }
      o["split"] = .number(total / 2)
      return .object(o)
    }
    #expect(w.app.commit([("bills", "b1", DomainRow.bill("b1", total: 100, photo: "p1"))]))
    await w.app.syncAccount()
    var cloud = DomainRow.bill("b1", total: 200, revision: 3).json
    w.fake.put("\(DomainWire.ws)/bills/b1", cloud)
    #expect(w.app.commit([("bills", "b1", DomainRow.bill("b1", total: 120, photo: "p1", revision: 2))]))
    await w.app.syncAccount()
    let conflict = try #require(w.app.syncConflicts.first)
    #expect(conflict.path == "workspaces/\(AppModel.workspaceId)/bills/b1")

    if case var .object(o) = cloud { o["split"] = .number(5); cloud = .object(o) }
    w.fake.put("\(DomainWire.ws)/bills/b1", cloud)
    #expect(await w.app.takeCloud(conflict) == false, "a cloud copy with a derived value is refused")

    w.fake.put("\(DomainWire.ws)/bills/b1", DomainRow.bill("b1", total: 200, revision: 3).json)
    #expect(await w.app.takeCloud(conflict))
    let bill = try #require(w.app.store.records["bills/b1"])
    #expect(bill["total"] == .number(200))
    #expect(bill["split"] == .number(100))
    #expect(bill["photo_local_id"] == .string("p1"))
  }

  /// Using the account's workspace after a Google link brings its whole tree: app rows and nested rows, derived fields
  /// filled again, and any cloud row the table refuses left out.
  @Test func usingTheAccountWorkspaceBringsItsAppRows() async throws {
    let w = try DomainWire(syncOn: false)
    defer { w.fixture.cleanUp() }
    w.app.fillDerived = { _, record, _ in
      guard case var .object(o) = record else { return record }
      o["split"] = .number(7)
      return .object(o)
    }
    let ws = "workspaces/\(AppModel.workspaceId)"
    let linker = WorkspaceLinker()
    linker.answer = .inUse(LinkHandle("test-credential"))
    linker.accountWorkspace = try #require(w.app.store.records["workspace/\(AppModel.workspaceId)"])
    linker.accountRows = [
      "\(ws)/things/t1": DomainRow.thing("t1").json,
      "\(ws)/things/t1/revisions/r1": DomainRow.thing("r1").json,
      "\(ws)/bills/b1": DomainRow.bill("b1", total: 9).json,
      "\(ws)/bills/b2": DomainRow.bill("b2", total: 9, split: 3).json,
      "\(ws)/things/t2": DomainRow.thing("t2", photo: "p").json,
      "\(ws)/notes/n1": DomainRow.thing("n1").json,
    ]
    w.app.linker = linker
    #expect(w.app.commit([("things", "old", DomainRow.thing("old"))]))
    _ = await w.app.linkGoogle()
    try #require(await w.app.useAccountWorkspace())
    let keys = w.app.store.records.keys.filter { !$0.hasPrefix("workspace/") }.sorted()
    #expect(keys == ["bills/b1", "things/t1", "things/t1/revisions/r1"], "\(keys)")
    #expect(w.app.store.records["bills/b1"]?["split"] == .number(7))
  }
}
