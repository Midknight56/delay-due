import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

/// DEVICE-READ-LIMIT: the gate screen's check is bounded. A ready check that never answers shows not ready after at
/// most 5 s, and the next check reads again.
@MainActor
struct GateCheckTests {
  @Test func aStalledReadyCheckShowsNotReadyAndTheNextCheckReadsAgain() async {
    let id = Dates.newId()
    let folder = FileManager.default.temporaryDirectory.appending(path: id)
    defer { try? FileManager.default.removeItem(at: folder) }
    let backend = FakeBackend([])
    let app = AppModel(folder: folder, defaults: UserDefaults(suiteName: id)!, backend: backend)
    #expect(app.gateState == .ready, "the known state shows at once")
    backend.stall(.availability)
    let start = ContinuousClock.now
    await app.refreshGate()
    let took = start.duration(to: .now)
    #expect(app.gateState == .checkFailed(timedOut: true))
    #expect(took < .seconds(7), "\(took)")
    backend.stall(.availability, on: false)
    await app.refreshGate()
    #expect(app.gateState == .ready)
  }
}
