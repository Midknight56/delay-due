import Foundation
import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct RestartApplyTests {
  let fixture = WorkspaceFixture()

  func savedButNotApplied() async throws -> Workspace {
    let app = fixture.makeApp()
    try #require(app.startTestWorkspace(name: "Studio"))
    var job = CloudJob(id: "job-r09", kind: "rename", feature: "rename", payload: "",
                       deviceId: app.prefs.deviceId, now: .now, approved: true)
    job.status = .done
    job.result = "Renamed studio"
    try await app.jobStore.save(job)
    return try #require(app.workspace)
  }

  func reopen(online: Bool) -> AppModel {
    fixture.makeApp(online: online, finishedJobHandlers: ["rename": { job, workspace in
      guard let name = job.result else { return nil }
      var updated = workspace
      updated.name = name
      return updated
    }])
  }

  func waitForResult(_ app: AppModel) async {
    for _ in 0..<200 {
      if app.workspace?.name == "Renamed studio" { return }
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  @Test func aSavedResultLandsOnceAtTheNextStartWithNoSignal() async throws {
    defer { fixture.cleanUp() }
    let original = try await savedButNotApplied()
    let app = reopen(online: false)
    await waitForResult(app)
    #expect(app.workspace?.name == "Renamed studio")
    #expect(app.workspace?.revision == original.revision + 1)
    await app.applyFinishedJobs()
    #expect(app.workspace?.revision == original.revision + 1)
  }

  @Test func aThirdStartAddsNothing() async throws {
    defer { fixture.cleanUp() }
    let original = try await savedButNotApplied()
    let second = reopen(online: true)
    await waitForResult(second)
    #expect(second.workspace?.revision == original.revision + 1)
    let third = reopen(online: true)
    await third.applyFinishedJobs()
    #expect(third.workspace?.name == "Renamed studio")
    #expect(third.workspace?.revision == original.revision + 1)
  }
}
