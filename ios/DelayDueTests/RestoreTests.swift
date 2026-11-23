import Foundation
import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct RestoreTests {
  @Test func roundTripSaveClearOpenRestoresTheWorkspace() async throws {
    let source = WorkspaceFixture()
    let target = WorkspaceFixture()
    defer { source.cleanUp(); target.cleanUp() }
    let app = source.makeApp()
    let restored = target.makeApp()
    try #require(app.startTestWorkspace(name: "Studio"))
    let original = try #require(app.workspace)
    let url = try #require(app.makeArchive())
    guard case let .ready(key, date, name, count) = restored.restore(from: url) else {
      Issue.record("The copy could not be read")
      return
    }
    #expect(name == original.name && date == app.today() && count == 1)
    #expect(restored.workspace == nil)
    try #require(restored.openOlderWorkspace(key))
    #expect(restored.workspace?.name == original.name)
    #expect(restored.workspace?.id == original.id)
    #expect(restored.workspace?.createdAt == original.createdAt)
    #expect(restored.olderWorkspaces().isEmpty)
  }

  @Test func openingAnOlderWorkspaceKeepsTheWorkspaceInUse() throws {
    let wire = SyncWire(syncOn: false)
    defer { wire.fixture.cleanUp() }
    let url = try #require(wire.app.makeArchive())
    wire.rename("New studio")
    guard case let .ready(key, _, _, _) = wire.app.restore(from: url) else {
      Issue.record("The copy could not be read")
      return
    }
    try #require(wire.app.openOlderWorkspace(key))
    #expect(wire.app.workspace?.name == "Studio")
    #expect(wire.app.workspace?.revision == 3)
    #expect(wire.app.olderWorkspaces().map(\.name) == ["New studio"])
    #expect(wire.app.prefs.tourDone == false)
  }

  @Test func anInvalidRecordAPathTrickAForeignFileAndATooBigFileChangeNothing() throws {
    let r = Rig()
    defer { r.fixture.cleanUp() }
    let initial = r.app.store.records
    var copy = try #require(r.app.copyJSON()?.objectValue)
    let invalid = r.app.folder.appending(path: "invalid.json")
    copy["workspace"] = .object(["name": .string("Invalid")])
    try Exporter.write(.object(copy), to: invalid)
    #expect(r.app.restore(from: invalid) == .failed(.bad))
    #expect(!r.app.openOlderWorkspace("../invalid.json"))

    copy["format"] = .string("another-app")
    try Exporter.write(.object(copy), to: invalid)
    #expect(r.app.restore(from: invalid) == .failed(.bad))

    let file = try FileHandle(forWritingTo: invalid)
    try file.truncate(atOffset: UInt64(Exporter.maxBytes + 1))
    try file.close()
    #expect(r.app.restore(from: invalid) == .failed(.tooBig))
    #expect(r.app.store.records == initial)
    #expect(r.app.olderWorkspaces().isEmpty)
  }
}
