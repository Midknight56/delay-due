import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

@MainActor
struct RealBackendTests {
  @Test func noBackendMeansNoModelBackend() {
    let id = Dates.newId()
    let folder = FileManager.default.temporaryDirectory.appending(path: id)
    let app = AppModel(folder: folder, defaults: UserDefaults(suiteName: id)!)
    defer { try? FileManager.default.removeItem(at: folder) }
    #expect(app.ai.backend is NoModelBackend)
    #expect(app.gateState != .ready)
  }

  @Test func theCloudListsComeFromTheAllowListFile() throws {
    let url = Rig.sharedURL.appending(path: "tables/model-allowlist.json")
    let names = try JSONDecoder().decode([String].self, from: Data(contentsOf: url))
    try #require(!names.isEmpty)
    let r = Rig()
    defer { r.fixture.cleanUp() }
    #expect(r.app.ai.modelNames == names)
  }
}
