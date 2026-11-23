import Foundation
import HybridKit
import Testing
@testable import DelayDue

/// DD-SCREENS-1: Setup saves the one workspace, New delay starts a draft from shared/tables/case_defaults.json, the
/// list splits Open from Done, and a case goes up under workspaces/{ws}/cases/{id} with no device only field.
@MainActor
struct CasesTests {
  @Test func setupSavesOneWorkspaceNamedAfterTheAppOnce() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.startDelaySetup())
    #expect(app.workspace?.name == "Delay Due")
    #expect(app.startDelaySetup() == false, "the setup guard refuses a second workspace")
    #expect(fixture.makeApp().store.records.keys.filter { $0.hasPrefix("workspace/") }.count == 1)
  }

  @Test func newDelayStartsADraftFromTheDefaultsTable() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    let stored = try #require(rig.app.store.records["cases/\(id)"])
    let defaults = try JSONValue(data: Data(contentsOf: Rig.sharedURL.appending(path: "tables/case_defaults.json")))
    for (key, value) in try #require(defaults["draft"]?.objectValue) {
      #expect(stored[key] == value, "\(key)")
    }
    #expect(stored["id"] == .string(id))
    #expect(stored["created_at"]?.stringValue?.hasSuffix("Z") == true)
    #expect(rig.app.cases.map(\.id) == [id])
    let row = try #require(rig.app.cases.first)
    #expect(row.flight == nil && row.day == nil, "a blank flight and date read as pending")
    #expect(!row.done)
  }

  @Test func caseIdsAreTimeOrderedLikeTheKit() {
    let early = RecordIds.newId(now: Date(timeIntervalSince1970: 1_700_000_000))
    let late = RecordIds.newId(now: Date(timeIntervalSince1970: 1_700_000_001))
    #expect(early.count == 26 && late.count == 26)
    #expect(early < late)
    #expect(SyncTable.isRecordId(early))
    // The kit's web ids: 10 time characters in Crockford base32, then 16 random ones.
    #expect(early.prefix(10) == "01HF7YAT00")
    #expect(early.allSatisfy { "0123456789ABCDEFGHJKMNPQRSTVWXYZ".contains($0) })
  }

  @Test func nullAndEmptyFieldsReadAsPending() {
    let blank = DelayCase(id: "a", flightNo: "", incidentDate: "", state: "draft", createdAt: "x")
    let null = DelayCase(id: "b", flightNo: nil, incidentDate: nil, state: "draft", createdAt: "x")
    let filled = DelayCase(id: "c", flightNo: "AC123", incidentDate: "2026-10-04", state: "answered", createdAt: "x")
    #expect(blank.flight == nil && blank.day == nil)
    #expect(null.flight == nil && null.day == nil)
    #expect(filled.flight == "AC123" && filled.day == "2026-10-04")
    #expect(filled.done)
  }

  @Test func openAndDoneSplitOnTheAnsweredState() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let open = try #require(rig.app.newCase())
    let done = try #require(rig.app.newCase())
    var record = try #require(rig.app.store.records["cases/\(done)"]?.objectValue)
    for (key, value) in DelayCase.answeredSample { record[key] = value }
    #expect(rig.app.commit([("cases", done, RawJSON(.object(record)))]))
    #expect(rig.app.cases(done: false).map(\.id) == [open])
    #expect(rig.app.cases(done: true).map(\.id) == [done])
  }

  /// Red first: New delay failed on the null draft fields ("flight_no: expected string, got null").
  @Test func aDraftSavesWithNullFlightFieldsButAVerdictWithANullIsRefused() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    #expect(rig.app.store.records["cases/\(id)"]?["flight_no"] == .null)
    var record = try #require(rig.app.store.records["cases/\(id)"]?.objectValue)
    for (key, value) in DelayCase.answeredSample { record[key] = value }
    record["state"] = .string("verdict")
    #expect(rig.app.commit([("cases", id, RawJSON(.object(record)))]))
    record["flight_no"] = .null
    #expect(!rig.app.commit([("cases", id, RawJSON(.object(record)))]))
    #expect(rig.app.store.records["cases/\(id)"]?["flight_no"] == .string("AC123"), "the refused save changed nothing")
  }

  @Test func aCaseGoesUpUnderItsWorkspacePathWithNoDeviceOnlyField() async throws {
    let w = SyncWire()
    defer { w.fixture.cleanUp() }
    let id = try #require(w.app.newCase())
    var record = try #require(w.app.store.records["cases/\(id)"]?.objectValue)
    record["booking_ref"] = .string("XK7Q2M")
    record["passenger_names"] = .array([.string("Sam Lee")])
    record["delay_minutes"] = .number(200)
    #expect(w.app.commit([("cases", id, RawJSON(.object(record)))]))
    await w.app.syncAccount()
    let cloud = try #require(w.fake.stored["\(SyncWire.workspacePath)/cases/\(id)"])
    #expect(cloud["booking_ref"] == nil)
    #expect(cloud["passenger_names"] == nil)
    #expect(cloud["delay_minutes"] == .null, "a derived field goes up as null")
    #expect(cloud["pack"] == .string("ca-appr"))
    #expect(!w.account.ops.contains { $0.data?.serialized().contains("XK7Q2M") == true })
    #expect(w.app.store.records["cases/\(id)"]?["booking_ref"] == .string("XK7Q2M"), "the phone keeps its own field")
  }
}
