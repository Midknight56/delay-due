import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

@MainActor
struct LapseHoldTests {
  let folder = FileManager.default.temporaryDirectory.appending(path: "shell-lapse-\(UUID().uuidString)")
  let suite = "shell-lapse-\(UUID().uuidString)"

  func model(_ fake: FakeBackend) -> AppModel {
    AppModel(shared: Rig.sharedURL, folder: folder, defaults: UserDefaults(suiteName: suite)!, backend: fake,
             online: false, now: { "2026-11-18" })
  }

  @Test func aLapsedSendIsHeldAsUncertainUntilTryNow() async throws {
    let fake = FakeBackend([], availability: .available)
    let first = model(fake)
    var job = CloudJob(id: "job-r10", kind: "work", feature: "work", payload: "Work payload",
                       deviceId: first.prefs.deviceId, now: Date(), approved: true)
    // The send went out and its lease expired before a result was saved.
    job.status = .running
    try await first.jobStore.save(job)

    let app = model(fake)
    await app.runQueue()
    let held = try #require(app.jobs.first { $0.id == job.id })
    #expect(held.status == .failed && held.uncertain == true)
    #expect(fake.requests.isEmpty, "a lapsed send is never sent again by itself")
    #expect(app.jobNote(held) == S.t("job.uncertain"))
    #expect(app.canTryNow(held))
    #expect(app.jobNote(CloudJob(id: "x", kind: "work", feature: "work", payload: "", deviceId: "d", now: Date())) == nil)

    // A restart keeps the mark.
    let again = model(fake)
    await again.refreshJobs()
    #expect(again.jobs.first { $0.id == job.id }?.uncertain == true)

    // Retry sends the same job again, not a new one, and the mark goes.
    await again.tryNow(job.id)
    let sent = try #require(again.jobs.first { $0.id == job.id })
    #expect(sent.status == .waiting && sent.uncertain != true)
    #expect(again.jobs.filter { $0.kind == "work" }.count == 1)
  }
}
