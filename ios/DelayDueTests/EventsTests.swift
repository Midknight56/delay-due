import Foundation
import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct EventsTests {
  static func sent() throws -> Set<String> {
    let root = StringsOnlyTests.sourceRoot
    var out: Set<String> = []
    for file in (FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String] ?? []) where file.hasSuffix(".swift") {
      let text = try String(contentsOf: root.appending(path: file), encoding: .utf8)
      for match in text.matches(of: /(?:^|[^\w])log\("([a-z0-9_]+)"/) { out.insert(String(match.1)) }
      for match in text.matches(of: /(?:^|[^\w])act\("([a-z0-9_]+)"/) { out.formUnion(["\(match.1)_start", "\(match.1)_end"]) }
    }
    return out
  }

  @Test func everySentNameIsInTheTable() throws {
    let rig = Rig(workspace: false)
    defer { rig.fixture.cleanUp() }
    let sent = try Self.sent()
    #expect(!sent.isEmpty)
    #expect(sent.subtracting(rig.app.events.names).isEmpty)
  }

  @Test func theActionsLogOneStartAndOneEndWithTheirResult() async throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = rig.app
    app.setSync(true)
    try #require(app.makeArchive() != nil)
    await app.deleteAllData()

    let events = app.telemetry.ring
    for action in ["sync_change", "archive", "delete_data"] {
      let names = events.filter { $0.name.hasPrefix(action) }.map(\.name)
      #expect(names == ["\(action)_start", "\(action)_end"])
    }
    #expect(events.last { $0.name == "sync_change_end" }?.params["on"] == .word("1"))
    #expect(events.last { $0.name == "archive_end" }?.params["result"] == .word("success"))
  }

  @Test func anUnknownEventIsRefused() {
    let rig = Rig(workspace: false)
    defer { rig.fixture.cleanUp() }
    let before = rig.app.telemetry.ring.count
    let unknown = "not_in_the_table"
    rig.app.log(unknown)
    #expect(rig.app.telemetry.ring.count == before)
  }
}
