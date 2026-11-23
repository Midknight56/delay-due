import Foundation
import HybridKit

/// One case as the Cases list and the Case page read it (shared/schemas/case.schema.json).
nonisolated struct DelayCase: Decodable, Equatable, Identifiable, Sendable {
  let id: String
  var flightNo: String?
  var incidentDate: String?
  var state: String
  var createdAt: String

  enum CodingKeys: String, CodingKey {
    case id, state
    case flightNo = "flight_no"
    case incidentDate = "incident_date"
    case createdAt = "created_at"
  }

  /// The flight number, or nil while it is blank (null, or the defaults table's blank): the screens say pending.
  var flight: String? { Self.filled(flightNo, blank: "flight_no") }
  /// The incident day, or nil while it is blank, the same way.
  var day: String? { Self.filled(incidentDate, blank: "incident_date") }
  var done: Bool { state == "answered" }

  private static func filled(_ value: String?, blank key: String) -> String? {
    guard let value, !value.isEmpty, value != CaseDefaults.table.draft[key]?.stringValue else { return nil }
    return value
  }

  #if DEBUG
  /// The fields that turn a draft into an answered case, for tests and the -seedCases launch.
  static let answeredSample: [String: JSONValue] = [
    "flight_no": .string("AC123"), "incident_date": .string("2026-10-04"),
    "sched_arrival": .string("2026-10-04T18:00:00Z"), "actual_arrival": .string("2026-10-04T22:10:00Z"),
    "sent_on": .string("2026-10-06"), "received_on": .string("2026-10-06"), "answered_on": .string("2026-10-20"),
    "state": .string("answered"),
  ]
  #endif
}

/// shared/tables/case_defaults.json: the fixed currency and the draft every new case starts from.
nonisolated struct CaseDefaults: Sendable {
  let currency: String
  let draft: [String: JSONValue]

  static let table = DomainFiles.loadForLaunch { try load(shared: AppInfo.sharedURL) }

  static func load(shared: URL) throws -> CaseDefaults {
    let url = shared.appending(path: "tables/case_defaults.json")
    let file = try JSONValue(data: Data(contentsOf: url))
    guard let currency = file["currency"]?.stringValue, let draft = file["draft"]?.objectValue else {
      throw DomainFiles.LoadError.invalid(file: url.lastPathComponent, reason: "needs currency and draft")  // words-ok: a launch error for logs
    }
    return CaseDefaults(currency: currency, draft: draft)
  }
}

/// The kit's record ids (hybrid-kit web/src/ids.ts): 10 time characters then 16 random ones in Crockford base32, so
/// ids sort by the time they were made.
nonisolated enum RecordIds {
  static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

  static func newId(now: Date = .now) -> String {
    var t = UInt64(max(0, (now.timeIntervalSince1970 * 1000).rounded(.down)))
    var time = ""
    for _ in 0..<10 {
      time = String(alphabet[Int(t % 32)]) + time
      t /= 32
    }
    var random = SystemRandomNumberGenerator()
    return time + String((0..<16).map { _ in alphabet[Int(random.next(upperBound: UInt64(32)))] })
  }
}

/// A JSON value as a store row (the store saves any Encodable).
nonisolated struct RawJSON: Encodable {
  let value: JSONValue
  init(_ value: JSONValue) { self.value = value }

  func encode(to encoder: any Encoder) throws {
    var box = encoder.singleValueContainer()
    switch value {
    case .null: try box.encodeNil()
    case let .bool(b): try box.encode(b)
    case let .number(n): if n == n.rounded(), abs(n) < 9e15 { try box.encode(Int64(n)) } else { try box.encode(n) }
    case let .string(s): try box.encode(s)
    case let .array(a): try box.encode(a.map(RawJSON.init))
    case let .object(o): try box.encode(o.mapValues(RawJSON.init))
    }
  }
}

extension AppModel {
  /// S02 Start: the one workspace, named after the app. The workspace guard refuses a second one.
  @discardableResult
  func startDelaySetup() -> Bool { startWorkspace(name: AppInfo.name) }

  /// S03 New delay: a draft from the defaults table under a new time ordered id; nil when it did not save.
  func newCase(now: Date = .now) -> String? {
    guard workspace != nil else { return nil }
    let id = RecordIds.newId(now: now)
    let stamp = Dates.stamp(now)
    var record = CaseDefaults.table.draft
    record["id"] = .string(id)
    record["created_at"] = .string(stamp)
    record["updated_at"] = .string(stamp)
    return commit([("cases", id, RawJSON(.object(record)))]) ? id : nil
  }

  func readCases() -> [DelayCase] { store.all("cases", as: DelayCase.self).sorted { $0.id > $1.id } }

  #if DEBUG
  /// -seedCases: an open draft and an answered case, for the filter test and its pictures.
  func seedCases() {
    guard newCase(now: Date(timeIntervalSince1970: 1_790_000_000)) != nil, let id = newCase(),
          case var .object(record)? = store.records["cases/\(id)"] else { return }
    for (key, value) in DelayCase.answeredSample { record[key] = value }
    commit([("cases", id, RawJSON(.object(record)))])
  }
  #endif

  /// Open is every case not answered yet; Done is the answered ones.
  func cases(done: Bool) -> [DelayCase] { cases.filter { $0.done == done } }
}
