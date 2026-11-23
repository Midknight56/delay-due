import Foundation
import HybridKit
import Testing
@testable import DelayDue

/// An app's workspace_fields.schema.json may require its own fields. Tests add the sample of those fields to every
/// workspace they make, and the workspace record keeps app fields through every save.
@MainActor
struct WorkspaceFieldsTests {
  @Test func theSampleLoadsAndHoldsNoShellField() throws {
    #expect(throws: Never.self) { try WorkspaceSample.load(shared: AppInfo.sharedURL) }
    #expect(WorkspaceSample.fields.keys.allSatisfy { !WorkspaceSample.shellKeys.contains($0) })
  }

  @Test func aMissingSampleReadsAsEmpty() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "no-sample-\(UUID().uuidString)")
    #expect(try WorkspaceSample.load(shared: folder).isEmpty)
  }

  @Test func aSampleFieldThatIsAShellFieldIsAnError() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "sample-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder.appending(path: "fixtures"), withIntermediateDirectories: true)
    try Data(#"{"currency": "CAD", "name": "Clash"}"#.utf8).write(to: folder.appending(path: "fixtures/workspace_fields.sample.json"))
    #expect(throws: WorkspaceSample.LoadError.shellField("name")) { try WorkspaceSample.load(shared: folder) }
  }

  @Test func appFieldsSurviveDecodingAndEncodingTheWorkspace() throws {
    let json = #"{"id": "w", "name": "Studio", "schema_version": 1, "revision": 2, "created_at": "a", "updated_at": "b", "currency": "CAD", "rate": 15.5}"#
    let workspace = try JSONDecoder().decode(Workspace.self, from: Data(json.utf8))
    #expect(workspace.fields == ["currency": .string("CAD"), "rate": .number(15.5)])
    let back = try JSONValue(data: JSONEncoder().encode(workspace))
    #expect(back["currency"] == .string("CAD"))
    #expect(back["rate"] == .number(15.5))
    #expect(back["name"] == .string("Studio"))
  }

  @Test func startingAWorkspaceSavesTheAppFields() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    try #require(app.startTestWorkspace(name: "Studio"))
    #expect(app.workspace?.fields == WorkspaceSample.fields)
  }

  @Test func anAppsRequiredFieldsAreRequiredOnTheWorkspace() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "shared-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.copyItem(at: AppInfo.sharedURL, to: folder)
    let fields = folder.appending(path: "schemas/workspace_fields.schema.json")
    try? FileManager.default.removeItem(at: fields)
    try Data(#"{"type": "object", "required": ["currency"], "properties": {"currency": {"type": "string", "pattern": "^[A-Z]{3}$"}}}"#.utf8).write(to: fields)
    let guardFor = try #require(Schemas.load(shared: folder)["workspace.schema.json"])
    let shell: [String: JSONValue] = ["id": .string(AppModel.workspaceId), "name": .string("Studio"), "schema_version": .number(1),
                                      "revision": .number(1), "created_at": .string("2026-11-22T10:00:00.000Z"),
                                      "updated_at": .string("2026-11-22T10:00:00.000Z")]
    #expect(!guardFor.validate(.object(shell)).isEmpty, "a workspace without the app's required field passes")
    #expect(guardFor.validate(.object(shell.merging(["currency": .string("CAD")]) { a, _ in a })).isEmpty)
  }
}
