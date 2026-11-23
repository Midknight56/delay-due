import Foundation
import HybridKit
import Testing
@testable import DelayDue

/// A row whose schema has if rules with not and allOf (Delay Due's case rules): a draft with its flight fields null is
/// saved; a verdict with one null is refused. The store's check used to treat every "if not draft" as matching.
@MainActor
struct SchemaIfNotTests {
  static let rules = #"{"$id":"case_rules.schema.json","type":"object","additionalProperties":false,"required":["state","incident_type","flight_no","incident_date","sched_arrival","actual_arrival"],"properties":{"state":{"type":"string","enum":["draft","verdict","sent","answered"]},"incident_type":{"type":"string","enum":["delay","cancellation"]},"flight_no":{"anyOf":[{"type":"string","minLength":2},{"type":"null"}]},"incident_date":{"anyOf":[{"type":"string","minLength":2},{"type":"null"}]},"sched_arrival":{"anyOf":[{"type":"string","minLength":2},{"type":"null"}]},"actual_arrival":{"anyOf":[{"type":"string","minLength":2},{"type":"null"}]}},"allOf":[{"if":{"not":{"properties":{"state":{"const":"draft"}},"required":["state"]}},"then":{"properties":{"flight_no":{"type":"string"},"incident_date":{"type":"string"},"sched_arrival":{"type":"string"}}}},{"if":{"allOf":[{"not":{"properties":{"state":{"const":"draft"}},"required":["state"]}},{"properties":{"incident_type":{"const":"delay"}},"required":["incident_type"]}]},"then":{"properties":{"actual_arrival":{"type":"string"}}}}]}"#

  func store() throws -> (LocalStore, URL) {
    let folder = FileManager.default.temporaryDirectory.appending(path: "schema-if-not-\(UUID().uuidString)")
    let guards = ["cases.schema.json": SchemaGuard(schema: try JSONValue(json: Self.rules))]
    return (LocalStore(file: "workspace.json", folder: folder, guards: guards), folder)
  }

  func row(_ state: String, flight: JSONValue = .null) -> JSONValue {
    let filled = state != "draft"
    func text(_ value: String) -> JSONValue { filled ? .string(value) : .null }
    return .object(["state": .string(state), "incident_type": .string("delay"), "flight_no": filled ? flight : .null,
                    "incident_date": text("2026-11-23"), "sched_arrival": text("2026-11-23T11:00:00-05:00"),
                    "actual_arrival": text("2026-11-23T17:20:00-05:00")])
  }

  @Test func aDraftWithNullFlightFieldsSaves() throws {
    let (store, folder) = try store()
    defer { try? FileManager.default.removeItem(at: folder) }
    try store.put(json: row("draft"), kind: "cases", id: "a")
    #expect(store.records["cases/a"] != nil)
  }

  @Test func aVerdictWithANullFlightNumberIsRefused() throws {
    let (store, folder) = try store()
    defer { try? FileManager.default.removeItem(at: folder) }
    try store.put(json: row("verdict", flight: .string("AC123")), kind: "cases", id: "b")
    #expect(throws: (any Error).self) { try store.put(json: row("verdict"), kind: "cases", id: "c") }
    #expect(store.records["cases/c"] == nil)
  }
}
