import Foundation
import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct DomainFilesTests {
  @Test func emptyDomainFilesLeaveShellTablesUnchanged() throws {
    try withShared { shared in
      // Missing domain files act like empty files, so the shell can load before an app adds them.
      let words = try S.load(shared: shared)
      let events = try EventTable(url: shared.appending(path: "tables/events.json"))
      let schema = try workspaceSchema(shared)
      #expect(words.text("setup.title") == "Set up")
      #expect(events.names == ["setup_start"])
      #expect(schema["properties"]?["name"] == .object(["type": .string("string")]))

      try writeDomainFiles(in: shared)
      #expect(try S.load(shared: shared).table == words.table)
      #expect(try EventTable(url: shared.appending(path: "tables/events.json")).names == events.names)
      #expect(try workspaceSchema(shared) == schema)
    }
  }

  @Test func newDomainEntriesAreReadable() throws {
    try withShared { shared in
      try writeDomainFiles(
        in: shared,
        strings: #"{"domain.title":"Domain title"}"#,
        events: #"{"domain_open":{"count":"int"}}"#,
        fields: #"{"color":{"type":"string"}}"#
      )
      let words = try S.load(shared: shared)
      let events = try EventTable(url: shared.appending(path: "tables/events.json"))
      let schema = try workspaceSchema(shared)
      #expect(words.text("domain.title") == "Domain title")
      #expect(words.text("setup.title") == "Set up")
      #expect(events.allows("domain_open", ["count": .number(1)]))
      #expect(events.knows("setup_start"))
      #expect(schema["properties"]?["color"] == .object(["type": .string("string")]))
      #expect(schema["properties"]?["name"] == .object(["type": .string("string")]))
    }
  }

  @Test func duplicateStringNamesTheClashingKey() throws {
    try withShared { shared in
      try writeDomainFiles(in: shared, strings: #"{"setup.title":"Override"}"#)
      #expect {
        _ = try S.load(shared: shared)
      } throws: { error in
        error.localizedDescription.contains("setup.title")
      }
    }
  }

  @Test func duplicateEventNamesTheClashingKey() throws {
    try withShared { shared in
      try writeDomainFiles(in: shared, events: #"{"setup_start":{}}"#)
      #expect {
        _ = try EventTable(url: shared.appending(path: "tables/events.json"))
      } throws: { error in
        error.localizedDescription.contains("setup_start")
      }
    }
  }

  @Test func duplicateWorkspaceFieldNamesTheClashingKey() throws {
    try withShared { shared in
      try writeDomainFiles(in: shared, fields: #"{"name":{"type":"integer"}}"#)
      #expect {
        _ = try workspaceSchema(shared)
      } throws: { error in
        error.localizedDescription.contains("name")
      }
    }
  }

  private func workspaceSchema(_ shared: URL) throws -> JSONValue {
    try #require(Schemas.load(shared: shared)["workspace.schema.json"]).schema
  }

  /// A "feature" value is one of the app's registered feature ids or model_test; anything else is refused, with its reason.
  @Test func aFeatureValueTakesARegisteredIdOrModelTest() throws {
    try withShared { shared in
      try write(#"{"wait_cloud_shown":{"feature":"feature"}}"#, to: "tables/events.json", in: shared)
      let events = try EventTable(url: shared.appending(path: "tables/events.json"))
      let features: Set = ["f7_cuts"]
      #expect(events.allows("wait_cloud_shown", ["feature": .word("f7_cuts")], features: features))
      #expect(events.allows("wait_cloud_shown", ["feature": .word("model_test")], features: features))
      #expect(!events.allows("wait_cloud_shown", ["feature": .word("f9_none")], features: features))
      #expect(events.refusal("wait_cloud_shown", ["feature": .word("f9_none")], features: features)
        == #""wait_cloud_shown.feature" must be a registered feature"#)
      #expect(!events.allows("wait_cloud_shown", ["feature": .word("Words someone typed")], features: features))
      #expect(!events.allows("wait_cloud_shown", ["feature": .number(3)], features: features))
    }
  }

  /// The app's own events table reads the live feature list: a feature registered after launch is accepted.
  @Test func aFeatureRegisteredAfterLaunchIsAccepted() {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let logged = { app.telemetry.ring.filter { $0.name == "wait_cloud_shown" }.count }
    app.log("wait_cloud_shown", ["feature": .word("f8_late")])
    #expect(logged() == 0)
    app.ai.register(features: ["f8_late"])
    #expect(app.ai.featureIds.contains("f8_late"))
    app.log("wait_cloud_shown", ["feature": .word("f8_late")])
    #expect(logged() == 1)
    app.log("wait_cloud_shown", ["feature": .word("model_test")])
    #expect(logged() == 2)
  }

  private func withShared(_ run: (URL) throws -> Void) throws {
    let shared = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: shared) }
    for directory in ["tables", "schemas"] {
      try FileManager.default.createDirectory(at: shared.appending(path: directory), withIntermediateDirectories: true)
    }
    try write(#"{"app_id":""#  + AppInfo.shellId + #"","strings":{"setup.title":"Set up"}}"#,
              to: "tables/app.json", in: shared)
    try write(#"{"setup_start":{}}"#, to: "tables/events.json", in: shared)
    try write(#"{"type":"object","additionalProperties":false,"properties":{"name":{"type":"string"}}}"#,
              to: "schemas/workspace.schema.json", in: shared)
    try run(shared)
  }

  private func writeDomainFiles(in shared: URL, strings: String = "{}", events: String = "{}", fields: String = "{}") throws {
    try write(strings, to: "tables/strings.domain.en.json", in: shared)
    try write(events, to: "tables/events.domain.json", in: shared)
    try write(#"{"type":"object","properties":\#(fields)}"#, to: "schemas/workspace_fields.schema.json", in: shared)
  }

  private func write(_ json: String, to path: String, in shared: URL) throws {
    try Data(json.utf8).write(to: shared.appending(path: path))
  }
}
