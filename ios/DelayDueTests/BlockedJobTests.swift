import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

@MainActor
struct BlockedJobTests {
  func job(_ status: CloudJob.Status, device: String) -> CloudJob {
    var j = CloudJob(id: "j1", kind: "work", feature: "work", payload: "{}", deviceId: device, now: Date())
    j.status = status
    return j
  }

  @Test func aBlockedJobSaysSignInAgainAndOffersTryNow() {
    let r = Rig()
    let j = job(.blocked, device: r.app.prefs.deviceId)
    #expect(r.app.jobState(j) == "Sign in again")
    #expect(r.app.canTryNow(j))
    #expect(!r.app.canTryNow(job(.failed, device: r.app.prefs.deviceId)))
    #expect(r.app.canTryNow(job(.waiting, device: r.app.prefs.deviceId)))
  }
}
