import Foundation
import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct DomainRecordsTests {
  private static let shared = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "shared")

  private func records() throws -> JSONValue {
    try JSONValue(data: Data(contentsOf: Self.shared.appending(path: "fixtures/logic/domain_records.json")))
  }

  @Test(arguments: ["cases", "draft_case", "events", "cards"])
  func acceptsCloudRecord(_ name: String) throws {
    let record = try #require(try records()[name])
    let guards = try Schemas.load(shared: Self.shared)
    let table = try DomainFiles.syncTable(shared: Self.shared, guards: guards)
    let collection = name == "draft_case" ? "cases" : name
    let entry = try #require(table.collections[collection])
    let schema = try #require(guards[entry.schema])
    let issues = schema.validate(record)
    #expect(issues.isEmpty, "\(name): \(issues)")

    let id = try #require(record["id"]?.stringValue)
    let parent = collection == "events" ? "cases/\(try #require(record["case_id"]?.stringValue))/" : ""
    let path = "workspaces/workspace-1/\(parent)\(collection)/\(id)"
    #expect(table.refusal(path, record) == nil)
    #expect(table.cloudBody(path, record) == record)
  }

  @Test func domainTableKeepsParentsDerivedFieldsAndDeviceOnlyFields() throws {
    let guards = try Schemas.load(shared: Self.shared)
    let table = try DomainFiles.syncTable(shared: Self.shared, guards: guards)
    #expect(Set(table.collections.keys) == ["cases", "events", "cards"])
    #expect(table.collections["events"]?.parent == ["cases"])
    #expect(table.collections["cases"]?.derived == ["amount", "claim_by", "answer_due", "delay_minutes"])

    for (name, fields) in [("case.schema.json", ["booking_ref", "passenger_names", "notice_photo"]),
                           ("event.schema.json", ["photo_local_id"])] {
      let schema = try #require(guards[name])
      for field in fields {
        #expect(schema.schema["properties"]?[field] != nil)
        #expect(table.deviceOnly.contains(field))
      }
    }
  }

  struct Variation: Sendable, CustomTestStringConvertible {
    let testDescription: String
    var source = "cases"
    let fields: [String: JSONValue]
    var valid = false
  }

  private nonisolated static let blanks: [String: JSONValue] = [
    "flight_no": .null, "incident_date": .null, "sched_arrival": .null, "actual_arrival": .null,
  ]

  @Test(arguments: [
    Variation(testDescription: "verdict as draft with four blank flight fields",
              fields: blanks.merging(["state": .string("draft")]) { _, state in state }, valid: true),
    Variation(testDescription: "draft delay with four blank flight fields", source: "draft_case",
              fields: blanks.merging(["incident_type": .string("delay")]) { _, type in type }, valid: true),
    Variation(testDescription: "verdict with blank flight number", fields: ["flight_no": .null]),
    Variation(testDescription: "verdict with blank incident date", fields: ["incident_date": .null]),
    Variation(testDescription: "verdict with blank scheduled arrival", fields: ["sched_arrival": .null]),
    Variation(testDescription: "delay verdict with blank actual arrival", fields: ["actual_arrival": .null]),
    Variation(testDescription: "cancellation verdict with blank actual arrival",
              fields: ["incident_type": .string("cancellation"), "actual_arrival": .null], valid: true),
    Variation(testDescription: "draft cancellation with a refund and blank actual arrival", source: "draft_case",
              fields: ["chose_refund": .bool(true), "actual_arrival": .null], valid: true),
    Variation(testDescription: "verdict with unknown reason class", fields: ["device_read": .object(["class": .string("weather")])]),
    Variation(testDescription: "verdict with one letter flight number", fields: ["flight_no": .string("A")]),
    Variation(testDescription: "verdict with nonexistent incident date", fields: ["incident_date": .string("2027-02-30")]),
  ])
  func checksCaseVariation(_ variation: Variation) throws {
    var record = try #require(try records()[variation.source]?.objectValue)
    for (field, value) in variation.fields {
      if field == "device_read" {
        let read = try #require(record[field]?.objectValue)
        let changes = try #require(value.objectValue)
        record[field] = .object(read.merging(changes) { _, change in change })
      } else {
        record[field] = value
      }
    }
    let guards = try Schemas.load(shared: Self.shared)
    let schema = try #require(guards["case.schema.json"])
    let issues = schema.validate(.object(record))
    #expect(issues.isEmpty == variation.valid, "\(variation.testDescription): \(issues)")
  }
}
