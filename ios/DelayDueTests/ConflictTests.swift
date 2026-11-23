import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

@MainActor
struct ConflictTests {
  let w = SyncWire()

  func conflicted() async throws {
    await w.app.syncAccount()
    var other = try #require(w.fake.stored[SyncWire.workspacePath]?.objectValue)
    other["revision"] = .number(2)
    other["name"] = .string("Account studio")
    w.fake.put(SyncWire.workspacePath, .object(other))
    w.rename("Device studio")
    await w.app.syncAccount()
    try #require(w.app.syncConflicts.count == 1)
  }

  @Test func aChangeOnTwoDevicesWaitsAsAConflict() async throws {
    try await conflicted()
    #expect(w.app.syncConflicts.map(\.path) == [AppModel.workspacePath])
    #expect(w.app.conflictName(w.app.syncConflicts[0]) == "Device studio")
    #expect(w.fake.stored[SyncWire.workspacePath]?["name"] == .string("Account studio"))
  }

  @Test func useThisVersionSendsThisCopyAtTheNextRevision() async throws {
    try await conflicted()
    let cloudRev = try #require(w.fake.stored[SyncWire.workspacePath]?["revision"]?.numberValue)
    #expect(await w.app.keepMine(w.app.syncConflicts[0]))
    #expect(w.app.workspace?.revision == Int(cloudRev) + 1)
    await w.app.syncAccount()
    #expect(w.app.syncConflicts.isEmpty && w.app.syncWaiting == 0)
    #expect(w.fake.stored[SyncWire.workspacePath]?["name"] == .string("Device studio"))
    #expect(w.fake.stored[SyncWire.workspacePath]?["revision"]?.numberValue == cloudRev + 1)
  }

  @Test func aLaterChangeHeldBehindTheConflictGoesUpWithIt() async throws {
    try await conflicted()
    w.rename("Second device name")
    await w.app.syncAccount()
    #expect(w.app.syncConflicts.count == 1)
    #expect(await w.app.keepMine(w.app.syncConflicts[0]))
    await w.app.syncAccount()
    #expect(w.app.syncConflicts.isEmpty && w.app.syncWaiting == 0)
    #expect(w.fake.stored[SyncWire.workspacePath]?["name"] == .string("Second device name"))
  }

  @Test func useAccountVersionTakesTheAccountCopy() async throws {
    try await conflicted()
    #expect(await w.app.takeCloud(w.app.syncConflicts[0]))
    #expect(w.app.workspace?.name == "Account studio")
    #expect(w.app.syncConflicts.isEmpty && w.app.syncWaiting == 0)
    await w.app.syncAccount()
    #expect(w.fake.stored[SyncWire.workspacePath]?["name"] == .string("Account studio"))
  }

  @Test func withNoSignalNothingChanges() async throws {
    try await conflicted()
    w.fake.set(online: false)
    #expect(await w.app.takeCloud(w.app.syncConflicts[0]) == false)
    #expect(await w.app.keepMine(w.app.syncConflicts[0]) == false)
    #expect(w.app.workspace?.name == "Device studio" && w.app.syncConflicts.count == 1)
  }
}
