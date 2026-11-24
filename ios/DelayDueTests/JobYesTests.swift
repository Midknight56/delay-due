import Foundation
import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct JobYesTests {
  final class Calls: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var sends: Int { lock.withLock { count } }

    func send(_ job: CloudJob, _ model: String) async throws -> String {
      lock.withLock { count += 1 }
      return "Answer"
    }
  }

  func enableCloud(_ app: AppModel) {
    app.answerEligibility(adult: true, country: "CA")
    app.remoteFresh = true
    app.setCloudHelp(true)
  }

  @Test func withItsOwnSendTheJobSends() async throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    let calls = Calls()
    enableCloud(rig.app)
    await rig.app.registerJob(kind: "work", handler: calls.send)
    try await rig.app.enqueue(kind: "work", feature: "work", payload: "Describe a clear sky.")
    #expect(rig.app.consent.fileGrants.count == 1)
    #expect(rig.app.jobs.first?.isApproved == true)

    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(calls.sends == 1)
    #expect(rig.app.jobs.first?.status == .done)
  }

  @Test func aJobWhoseYesIsGoneNeverSends() async throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    let calls = Calls()
    enableCloud(rig.app)
    await rig.app.registerJob(kind: "work", handler: calls.send)
    try await rig.app.enqueue(kind: "work", feature: "work", payload: "Describe a clear sky.")
    rig.app.consent.fileGrants = []
    rig.app.saveConsent()
    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(calls.sends == 0)
    #expect(rig.app.jobs.first?.status != .done)
  }

  @Test func approvedJobsSkipRecordIdsAndStillHoldPhones() async throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    let calls = Calls()
    let app = rig.app
    enableCloud(app)
    app.personalScan = try PersonalScan(table: Data("[]".utf8))
    await app.registerJob(kind: "work", handler: calls.send)
    let id = "01ARZ3NDEK0000000000000000"
    let clean = "Part \(id) is missing."
    let personal = "For part \(id), call 902 555 0100."
    try await app.enqueue(kind: "work", feature: "work", payload: clean)
    try await app.enqueue(kind: "work", feature: "work", payload: personal)
    #expect(app.consent.fileGrants.count == 2)
    #expect(app.jobs.filter(\.isApproved).count == 2)

    app.setOnline(true)
    await app.runQueue()
    #expect(calls.sends == 1)
    #expect(app.jobs.first { $0.payload == clean }?.status == .done)
    #expect(app.jobs.first { $0.payload == personal }?.status != .done)
  }

  @Test func cloudHelpOffThenOnDoesNotRenewAnOldGrant() async throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    let calls = Calls()
    enableCloud(rig.app)
    await rig.app.registerJob(kind: "work", handler: calls.send)
    try await rig.app.enqueue(kind: "work", feature: "work", payload: "Describe a clear sky.")
    rig.app.setCloudHelp(false)
    enableCloud(rig.app)
    #expect(rig.app.consent.fileGrants.isEmpty)
    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(calls.sends == 0)
  }
}
