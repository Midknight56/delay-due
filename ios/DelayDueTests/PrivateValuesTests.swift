import Foundation
import HybridKit
import Testing
@testable import DelayDue

/// Values saved in the private table are held by the send check, whatever the field name, as web
/// (storedPersonalValues) and Android (PrivateData.records). The shell's own rows, record ids, short words and the
/// app's schema enum words are never held.
@MainActor
struct PrivateValuesTests {
  static let bill: JSONValue = .object([
    "holder": .string("Ada Renter"),
    "details": .array([.object(["reference": .string(" 40021187 ")]),
                       .array([.string(" Q "), .number(24), .bool(true), .null])]),
  ])

  func cloudApp(_ rig: Rig) -> AppModel {
    let app = rig.app
    app.answerEligibility(adult: true, country: "CA")
    app.remoteFresh = true
    app.setCloudHelp(true)
    return app
  }

  func save(_ app: AppModel, _ kind: String, _ id: String, _ value: JSONValue) {
    #expect(app.commitPrivate([(kind, id, Raw(value: value))]))
  }

  /// Saves plain JSON as it is, the way an app saves its own private row.
  struct Raw: Encodable {
    let value: JSONValue
    func encode(to encoder: any Encoder) throws {
      var box = encoder.singleValueContainer()
      switch value {
      case .null: try box.encodeNil()
      case let .bool(flag): try box.encode(flag)
      case let .number(number): try box.encode(number)
      case let .string(text): try box.encode(text)
      case let .array(items): try box.encode(items.map(Raw.init))
      case let .object(fields): try box.encode(fields.mapValues(Raw.init))
      }
    }
  }

  @Test func aSavedNameAndANestedAccountNumberAreHeldUnderFieldsNotInTheList() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = cloudApp(rig)
    // Field names no app lists as device only: the private table holds them whatever the name.
    #expect(app.syncTable.deviceOnly.isDisjoint(with: ["holder", "details", "reference"]), "fields absent from the list")
    let personal = S.t("up.personal")
    #expect(app.cloudBlock(text: "Contact ada renter.") == nil, "nothing saved yet")
    save(app, "bills", "b1", Self.bill)
    #expect(app.cloudBlock(text: "Contact ada renter.") == personal, "a name saved after startup")
    #expect(app.cloudBlock(text: "Check account 40021187.") == personal, "a nested account number")
    #expect(app.cloudBlock(text: "Describe a clear sky.") == nil, "an unrelated send")
  }

  @Test func oneCharacterStringsAndNonStringsAreNotHeld() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = cloudApp(rig)
    save(app, "bills", "b1", Self.bill)
    #expect(app.cloudBlock(text: "Q and 24 are true examples.") == nil)
  }

  @Test func theShellsOwnRowsAreNotHeld() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = cloudApp(rig)
    #expect(app.prefs.privateDevice == "unknown")
    app.consent.currentCountry = "US"
    app.consent.textFeatures = ["speak"]
    #expect(app.saveConsent())
    #expect(app.privateStore.get("consent", "self", as: Consent.self)?.textFeatures == ["speak"])
    save(app, "bills", "b1", Self.bill)
    #expect(app.cloudBlock(text: "Tell us: is this device unknown? Speak up") == nil)
    #expect(app.cloudBlock(text: "Contact Ada Renter.") == S.t("up.personal"))
  }

  @Test func recordIdsInPrivateRowsAreNotHeld() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = cloudApp(rig)
    let uuid = "4f9c2b1e-8d3a-4c6f-9b2e-7a1d5c3e8f60"
    let kitId = "01JD3K8Q4R7T2V9W5X6Y8Z0A1B"
    save(app, "cut-status", "bill-test", .array([.string(uuid), .string(kitId), .string(kitId.lowercased())]))
    save(app, "bills", "b1", Self.bill)
    #expect(app.cloudBlock(text: "Things \(uuid) and \(kitId) were cut.") == nil)
    #expect(app.cloudBlock(text: "Contact Ada Renter.") == S.t("up.personal"))
  }

  @Test func shortWordsAndSchemaEnumWordsAreNotHeld() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = cloudApp(rig)
    save(app, "card-source", "test", .object(["source": .string("device"),
                                              "other": .array([.string("cloud"), .string("us"), .string("yes")])]))
    save(app, "bills", "b1", Self.bill)
    let personal = S.t("up.personal")
    #expect(app.cloudBlock(text: "Is the device or the cloud ok with us? yes.") == nil)
    #expect(app.cloudBlock(text: "Contact Ada Renter.") == personal)
    #expect(app.cloudBlock(text: "Check account 40021187.") == personal)
  }

  @Test func appValuesAndStoredValuesBothHold() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = cloudApp(rig)
    app.personalValues = { ["Dana Reyes"] }
    save(app, "bills", "b1", Self.bill)
    let personal = S.t("up.personal")
    #expect(app.cloudBlock(text: "Owner Dana Reyes") == personal, "the app's own values")
    #expect(app.cloudBlock(text: "Contact Ada Renter.") == personal, "the stored values beside them")
    #expect(app.cloudBlock(text: "For job 7", personalFields: ["job 7"]) == personal, "request values")
  }

  @Test func aHeldQueuedSendNeverReachesTheBackend() async throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    let calls = JobYesTests.Calls()
    let app = cloudApp(rig)
    await app.registerJob(kind: "work", handler: calls.send)
    try await app.enqueue(kind: "work", feature: "work", payload: "Write to Ada Renter about the bill.")
    #expect(app.jobs.first?.isApproved == true)
    save(app, "bills", "b1", Self.bill)
    app.setOnline(true)
    await app.runQueue()
    #expect(calls.sends == 0)
    #expect(app.jobs.first?.status != .done)
  }
}
