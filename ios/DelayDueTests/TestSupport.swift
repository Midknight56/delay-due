import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

@MainActor
struct Rig {
  let fixture: WorkspaceFixture
  let app: AppModel

  init(steps: [FakeBackend.Step] = [], workspace: Bool = true, online: Bool = true,
       fixture: WorkspaceFixture = WorkspaceFixture(), shared: URL? = nil) {
    self.fixture = fixture
    app = fixture.makeApp(steps: steps, online: online, shared: shared)
    if workspace { #expect(app.startTestWorkspace(name: "Studio")) }
  }

  static let sharedURL = Bundle.main.url(forResource: "shared", withExtension: nil)!

  /// The scripted model the rig's app runs on.
  var backend: FakeBackend { app.ai.backend as! FakeBackend }
}

@MainActor
struct WorkspaceFixture {
  private let id = "delay-due-tests-\(UUID().uuidString)"
  private var folder: URL { FileManager.default.temporaryDirectory.appending(path: id) }

  func makeApp(steps: [FakeBackend.Step] = [], account: (any AccountRemote)? = nil, online: Bool = true,
               shared: URL? = nil,
               finishedJobHandlers: [String: (CloudJob, Workspace) -> Workspace?] = [:],
               backend: FakeBackend? = nil, credentialClock: any HybridKit.Clock = SystemClock()) -> AppModel {
    AppModel(shared: shared, folder: folder, defaults: UserDefaults(suiteName: id)!,
             backend: backend ?? FakeBackend(steps), online: online, account: account,
             now: { "2026-11-22" }, finishedJobHandlers: finishedJobHandlers, credentialClock: credentialClock)
  }

  /// A copy of the shell's shared folder with an app table (DOMAIN-SYNC): things, bills with the derived field split,
  /// revisions under things or bills, and the device only field photo_local_id.
  var domainShared: URL { FileManager.default.temporaryDirectory.appending(path: "\(id)-shared") }

  func makeDomainShared(table: String = DomainRow.table, deviceOnly: String = #"["photo_local_id"]"#) throws -> URL {
    let files = FileManager.default
    if !files.fileExists(atPath: domainShared.path) { try files.copyItem(at: Rig.sharedURL, to: domainShared) }
    let base = #""id":{"type":"string"},"photo_local_id":{"type":["string","null"]},"revision":{"type":"integer"},"created_at":{"type":"string"},"updated_at":{"type":"string"}"#
    let req = #""id","revision","created_at","updated_at""#
    let docs = [
      "tables/collections.domain.json": table,
      "tables/device_only.json": deviceOnly,
      "schemas/thing.schema.json": #"{"type":"object","additionalProperties":false,"required":[\#(req),"name"],"properties":{\#(base),"name":{"type":"string"}}}"#,
      "schemas/bill.schema.json": #"{"type":"object","additionalProperties":false,"required":[\#(req),"total","split"],"properties":{\#(base),"total":{"type":"number"},"split":{"type":["number","null"]}}}"#,
      "schemas/revision.schema.json": #"{"type":"object","additionalProperties":false,"required":[\#(req),"name"],"properties":{\#(base),"name":{"type":"string"}}}"#,
    ]
    for (path, text) in docs { try Data(text.utf8).write(to: domainShared.appending(path: path)) }
    return domainShared
  }

  func cleanUp() {
    try? FileManager.default.removeItem(at: domainShared)
    try? FileManager.default.removeItem(at: folder)
    UserDefaults(suiteName: id)?.removePersistentDomain(forName: id)
  }
}

extension AppModel {
  @discardableResult
  func startTestWorkspace(name: String) -> Bool { startWorkspace(name: name, fields: WorkspaceSample.fields) }
}


/// One app row for the DOMAIN-SYNC tests (things, bills, revisions).
struct DomainRow: Encodable {
  static let table = #"{"things":{"schema":"thing.schema.json"},"bills":{"schema":"bill.schema.json","derived":["split"]},"revisions":{"schema":"revision.schema.json","parent":["things","bills"]}}"#

  var id: String
  var name: String?
  var total: Double?
  var split: Double?
  var photo: String?
  var revision = 1
  var createdAt = "2026-11-22T10:00:00Z"
  var updatedAt = "2026-11-22T10:00:00Z"

  enum CodingKeys: String, CodingKey {
    case id, name, total, split, revision
    case photo = "photo_local_id", createdAt = "created_at", updatedAt = "updated_at"
  }

  static func thing(_ id: String, photo: String? = nil, revision: Int = 1) -> DomainRow {
    DomainRow(id: id, name: "Kettle", photo: photo, revision: revision)
  }

  static func bill(_ id: String, total: Double, split: Double? = nil, photo: String? = nil, revision: Int = 1) -> DomainRow {
    DomainRow(id: id, total: total, split: split, photo: photo, revision: revision)
  }

  /// A bill always carries its derived field, null when it has none, as every synced copy does.
  func encode(to encoder: any Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encodeIfPresent(name, forKey: .name)
    try c.encodeIfPresent(total, forKey: .total)
    if total != nil { try c.encode(split, forKey: .split) }
    try c.encodeIfPresent(photo, forKey: .photo)
    try c.encode(revision, forKey: .revision)
    try c.encode(createdAt, forKey: .createdAt)
    try c.encode(updatedAt, forKey: .updatedAt)
  }

  var json: JSONValue { try! JSONValue(data: JSONEncoder().encode(self)) }
}
