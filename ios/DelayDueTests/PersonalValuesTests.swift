import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

@MainActor
struct PersonalValuesTests {
  private let fixture = WorkspaceFixture()
  private let renter = "Ada Renter"
  private let prompt = "Contact Ada Renter about the kettle."

  private func start(shared: URL) -> Rig {
    let rig = Rig(steps: [.answer("A reply.", source: .inCloud)], online: false, fixture: fixture, shared: shared)
    rig.app.answerEligibility(adult: true, country: "CA")
    rig.app.remoteFresh = true
    rig.app.setCloudHelp(true)
    return rig
  }

  private func runApprovedSend(_ app: AppModel) async throws -> FakeBackend {
    let backend = try #require(app.ai.backend as? FakeBackend)
    await app.registerJob(kind: "work") { job, model in
      try await backend.respond(ModelRequest(prompt: job.payload, route: .cloud(model))).text
    }
    try await app.enqueue(kind: "work", feature: "work", payload: prompt)
    let job = try #require(app.jobs.first)
    #expect(job.isApproved)
    #expect(app.consent.fileGrants.contains { $0.workId == job.id })
    app.online = true
    app.refreshCloudFlag()
    await app.runQueue()
    return backend
  }

  @Test func aSavedRenterHoldsAnApprovedSendBeforeItReachesTheCloud() async throws {
    defer { fixture.cleanUp() }
    let shared = try fixture.makeDomainShared()
    let previous = fixture.makeApp(online: false, shared: shared)
    try #require(previous.commit([("things", "kettle", DomainRow.thing("kettle", photo: renter))]))

    let app = start(shared: shared).app
    #expect(app.personalScan.finding(prompt) == nil)
    #expect(app.cloudBlock(text: prompt) == S.t("up.personal"))
    let backend = try await runApprovedSend(app)
    #expect(backend.requests.isEmpty)
    #expect(app.jobs.first?.status == .waiting)
  }

  @Test func aValueSavedAfterStartHoldsTheNextSend() async throws {
    defer { fixture.cleanUp() }
    let app = try start(shared: fixture.makeDomainShared()).app
    #expect(app.cloudBlock(text: prompt) == nil)
    try #require(app.commit([
      ("things", "kettle", DomainRow.thing("kettle")),
      ("things/kettle/revisions", "first", DomainRow.thing("first", photo: renter)),
    ]))
    #expect(app.cloudBlock(text: prompt) == S.t("up.personal"))
    let backend = try await runApprovedSend(app)
    #expect(backend.requests.isEmpty)
  }

  @Test func aSendWithoutASavedPersonalValueGoesToTheCloud() async throws {
    defer { fixture.cleanUp() }
    let app = try start(shared: fixture.makeDomainShared()).app
    try #require(app.commit([("things", "kettle", DomainRow.thing("kettle"))]))
    #expect(app.cloudBlock(text: prompt) == nil)
    let backend = try await runApprovedSend(app)
    #expect(backend.requests.map(\.prompt) == [prompt])
    #expect(app.jobs.first?.status == .done)
  }

  @Test func anEmptyFieldListStillUsesTheExistingChecks() async throws {
    defer { fixture.cleanUp() }
    let app = try start(shared: fixture.makeDomainShared(deviceOnly: "[]")).app
    try #require(app.commit([("things", "kettle", DomainRow.thing("kettle", photo: renter))]))
    #expect(app.cloudBlock(text: "Contact ada@example.com.") == S.t("up.personal"))
    #expect(app.cloudBlock(text: prompt, personalFields: [renter]) == S.t("up.personal"))
    #expect(app.cloudBlock(text: prompt) == nil)
    let backend = try await runApprovedSend(app)
    #expect(backend.requests.map(\.prompt) == [prompt])
    #expect(app.jobs.first?.status == .done)
  }
}
