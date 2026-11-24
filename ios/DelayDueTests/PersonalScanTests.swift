import Foundation
import HybridKit
import Testing
@testable import DelayDue

/// The shared golden file (shell/shared/fixtures/logic/personal_scan.json) through the same scan cloudBlock uses.
@MainActor
struct PersonalScanTests {
  struct Case {
    let label: String
    let text: String
    let values: [String]
    let codes: Data
    let expected: String?
  }

  static func cases() throws -> [Case] {
    let url = AppInfo.sharedURL.appending(path: "fixtures/logic/personal_scan.json")
    let file = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let rows = try #require(file["cases"] as? [[String: Any]])
    return try rows.map { row in
      let reason = row["reason"] as? String
      return Case(label: try #require(row["label"] as? String), text: try #require(row["text"] as? String),
                  values: try #require(row["values"] as? [String]),
                  codes: try JSONSerialization.data(withJSONObject: try #require(row["codes"])),
                  expected: reason == "code" ? row["name"] as? String : reason)
    }
  }

  @Test func theSharedCasesGiveTheSameFirstFinding() throws {
    let cases = try Self.cases()
    #expect(cases.count == 41)
    for item in cases {
      let scan = try PersonalScan(table: item.codes)
      #expect(scan.finding(item.text, values: item.values) == item.expected, "\(item.label)")
    }
  }

  @Test func theSendChecksUseTheCodeTableAndValuesReadAtEachCheck() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = rig.app
    app.answerEligibility(adult: true, country: "CA")
    app.remoteFresh = true
    app.setCloudHelp(true)
    app.personalScan = try PersonalScan(table: Data(#"""
      [{"name":"booking","pattern":"\\b[A-Z]{2}[0-9][A-Z0-9]{2,5}\\b","allow":["AC[0-9]{3}"]}]
      """#.utf8))
    let personal = S.t("up.personal")
    #expect(app.cloudBlock(text: "Use booking qx7k2m at check-in.") == personal, "a lowercase booking code")
    #expect(app.cloudBlock(text: "Flight AC123 departs soon.") == nil, "an allowed flight number")

    var names: [String] = []
    app.personalValues = { names }
    #expect(app.cloudBlock(text: "Owner Dana-Reyes") == nil)
    names = ["Dana Reyes"]
    #expect(app.cloudBlock(text: "Owner Dana-Reyes") == personal, "a value added after startup")
  }

  /// The phone rule is the shared one (shared/logic/personalScan.ts): 10 or more digits with only spaces, dots,
  /// brackets or hyphens between. Record ids with short digit runs are not phone numbers.
  @Test func recordIdsAreNotPhoneNumbersButTenDigitsAre() throws {
    let scan = try PersonalScan(table: Data("[]".utf8))
    for id in ["c3a4ae16-bb95-4058-9dde-3deaf46522f4", "7924a438-6524-45ec-af44-b3d93e3790fa",
               "adb39b38-3182-430b-8db3-e8081e256d30"] {
      #expect(scan.finding(#"{"part_id":"\#(id)","back":["Rim dent"]}"#) == nil, "\(id)")
    }
    #expect(scan.finding("Call 902 555 0100 today") == "phone")
    #expect(scan.finding("Call +1 (902) 555-0100 today") == "phone")
    #expect(scan.finding("Call 902.555.0100 today") == "phone")
    #expect(scan.finding("Order 123-4567 ready") == nil, "7 digits is not a phone number in the shared rule")
  }

  /// Whole record ids (UUIDs and the kit's 26 character ids) are taken out before the phone rule, so their digit runs
  /// never read as a phone number. Fixed seeds, as the Android test, so a failure repeats.
  @Test func tenThousandSeededUuidsPass() throws {
    let scan = try PersonalScan(table: Data("[]".utf8))
    var random = Seeded(0x29ab47e1)
    let held = (1...10_000).filter { _ in
      var bytes = (0..<16).map { _ in UInt8.random(in: 0...255, using: &random) }
      bytes[6] = bytes[6] & 0x0f | 0x40
      bytes[8] = bytes[8] & 0x3f | 0x80
      let id = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9],
                           bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15])).uuidString
      return scan.finding("Part \(Bool.random(using: &random) ? id : id.lowercased()) is missing.") == "phone"
    }.count
    #expect(held == 0)
  }

  @Test func tenThousandSeededKitIdsPass() throws {
    let scan = try PersonalScan(table: Data("[]".utf8))
    var random = Seeded(0x29ab47e1)
    let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    let held = (1...10_000).filter { _ in
      let id = String(alphabet[Int.random(in: 0..<8, using: &random)]) +
        String((0..<25).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &random)] })
      return scan.finding("Part \(id) is missing.") == "phone"
    }.count
    #expect(held == 0)
  }

  @Test func aPhoneBesideARecordIdStillHolds() throws {
    let scan = try PersonalScan(table: Data("[]".utf8))
    for phone in ["902 555 0100", "+1 (902) 555-0100", "902.555.0100"] {
      #expect(scan.finding("Part 01JD3Q8Z5B7K2M4N6P8R0T1V3W and c3a4ae16-bb95-4058-9dde-3deaf46522f4: call \(phone).") == "phone",
              "\(phone)")
    }
    // A phone typed straight after an id, joined by a hyphen, is one token that is not an id, so it still holds.
    #expect(scan.finding("Ref 01JD3Q8Z5B7K2M4N6P8R0T1V3W-9025550100") == "phone")
  }

  @Test func recordIdsStillMatchEmailAndAppCodes() throws {
    let id = "01ARZ3NDEK0000000000000000"
    let scan = try PersonalScan(table: Data(#"""
      [{"name":"record","pattern":"\\b01ARZ3NDEK[0-9]{16}\\b"}]
      """#.utf8))
    #expect(scan.finding("Write to \(id)@example.com.") == "email")
    #expect(scan.finding("Part \(id) is missing.") == "record")
  }

  @Test func allThreePhoneFormatsBesideAnIdStillBlockSending() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let app = rig.app
    app.answerEligibility(adult: true, country: "CA")
    app.remoteFresh = true
    app.setCloudHelp(true)
    app.personalScan = try PersonalScan(table: Data("[]".utf8))
    let id = "01ARZ3NDEK0000000000000000"
    #expect(app.cloudBlock(text: "Part \(id) is missing.") == nil)
    for phone in ["902 555 0100", "+1 (902) 555-0100", "902.555.0100"] {
      #expect(app.cloudBlock(text: "For part \(id), call \(phone).") == S.t("up.personal"))
    }
  }
  @Test func aMissingOrBrokenCodeTableStopsTheStart() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder.appending(path: "tables"), withIntermediateDirectories: true)
    #expect(throws: DomainFiles.LoadError.self) { try PersonalScan.load(shared: folder) }
    try Data("{ not json".utf8).write(to: folder.appending(path: "tables/personal_codes.json"))
    #expect(throws: DomainFiles.LoadError.self) { try PersonalScan.load(shared: folder) }
    try Data("[]".utf8).write(to: folder.appending(path: "tables/personal_codes.json"))
    #expect(try PersonalScan.load(shared: folder).codes.isEmpty)
  }

  /// The phone rule is the shared one (shared/logic/personalScan.ts): 10 or more digits with only spaces, dots,
  /// brackets or hyphens between. The letter's date and record ids are not phone numbers.
  @Test func datesAndRecordIdsAreNotPhoneNumbersButTenDigitsAre() throws {
    let scan = try PersonalScan(table: Data("[]".utf8))
    #expect(scan.finding(#"{"flight_no":"AC 123","date":"2026-11-02","delay_minutes":380}"#) == nil)
    #expect(scan.finding(#"{"case_id":"c3a4ae16-bb95-4058-9dde-3deaf46522f4"}"#) == nil)
    #expect(scan.finding("Call 902 555 0100 today") == "phone")
    #expect(scan.finding("Call +1 (902) 555-0100 today") == "phone")
    #expect(scan.finding("Call 902.555.0100 today") == "phone")
    #expect(scan.finding("Order 123-4567 ready") == nil)
  }
}

/// A small fixed seed random source (SplitMix64), so the id tests run the same ids every time.
struct Seeded: RandomNumberGenerator {
  private var state: UInt64
  init(_ seed: UInt64) { state = seed }
  mutating func next() -> UInt64 {
    state &+= 0x9e3779b97f4a7c15
    var z = state
    z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
    z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
    return z ^ (z >> 31)
  }
}
