import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

@MainActor
struct Section6Tests {
  @Test func skipLogsTourEndOnce() {
    let r = Rig(workspace: false)
    defer { r.fixture.cleanUp() }
    r.app.finishTour(skipped: true)
    r.app.finishTour(skipped: true)
    let events = r.app.telemetry.ring.filter { $0.name == "tour_end" }
    #expect(events.count == 1)
    #expect(events.first?.params["skipped"] == .word("1"))
  }
}
