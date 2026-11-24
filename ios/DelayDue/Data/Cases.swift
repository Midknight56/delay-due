import DelayLogic
import Foundation
import HybridKit

/// One case as the Cases list and the Case page read it (shared/schemas/case.schema.json).
nonisolated struct DelayCase: Decodable, Equatable, Identifiable, Sendable {
  let id: String
  var flightNo: String?
  var incidentDate: String?
  var state: String
  var createdAt: String
  var schedArrival: String?
  var actualArrival: String?
  var incidentType: String?
  var carrierSize: String?
  var toldDaysBefore: String?
  var choseRefund: Bool?
  var noticeText: String?
  var deviceRead: CaseRead?
  var cloudRead: CaseRead?
  var chosenClass: String?
  var sentOn: String?
  var receivedOn: String?
  var answeredOn: String?
  /// Device only: never in the cloud copy.
  var bookingRef: String?
  var passengerNames: [String]?

  enum CodingKeys: String, CodingKey {
    case id, state
    case flightNo = "flight_no"
    case incidentDate = "incident_date"
    case createdAt = "created_at"
    case schedArrival = "sched_arrival"
    case actualArrival = "actual_arrival"
    case incidentType = "incident_type"
    case carrierSize = "carrier_size"
    case toldDaysBefore = "told_days_before"
    case choseRefund = "chose_refund"
    case noticeText = "notice_text"
    case deviceRead = "device_read"
    case cloudRead = "cloud_read"
    case chosenClass = "chosen_class"
    case sentOn = "sent_on"
    case receivedOn = "received_on"
    case answeredOn = "answered_on"
    case bookingRef = "booking_ref"
    case passengerNames = "passenger_names"
  }

  /// The fields the rule pack's verdict reads.
  var facts: CaseFacts {
    CaseFacts(flightNo: flightNo, incidentDate: incidentDate, schedArrival: schedArrival, actualArrival: actualArrival,
              incidentType: IncidentType(rawValue: incidentType ?? "") ?? .delay,
              carrierSize: CarrierSize(rawValue: carrierSize ?? "") ?? .unsure,
              toldDaysBefore: NoticeTiming(rawValue: toldDaysBefore ?? "") ?? .unsure,
              choseRefund: choseRefund ?? false, deviceRead: deviceRead?.read, cloudRead: cloudRead?.read,
              chosenClass: chosenClass)
  }

  /// The flight number, or nil while it is blank (a draft keeps it null): the screens say pending.
  var flight: String? { flightNo.flatMap { $0.isEmpty ? nil : $0 } }
  /// The incident day, or nil while it is blank, the same way.
  var day: String? { incidentDate.flatMap { $0.isEmpty ? nil : $0 } }
  var done: Bool { state == "answered" }

  /// A case is pending (draft) until its flight fields are filled.
  var missing: [String] { missingVerdictFields(facts) }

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

  /// -uiTest readerCase: the airline's words and the device reader's line on a case, as a confirmed notice leaves them.
  func seedReaderRead(_ id: String, words: String) {
    guard case var .object(record)? = store.records["cases/\(id)"] else { return }
    record["notice_text"] = .string(words)
    record["device_read"] = CaseRead(readClass: "control", quote: words, side: "device", model: "test-model",
                                     at: "2026-11-24T12:00:00.000Z").json
    commit([("cases", id, RawJSON(.object(record)))])
  }
  #endif

  /// Open is every case not answered yet; Done is the answered ones.
  func cases(done: Bool) -> [DelayCase] { cases.filter { $0.done == done } }
}
