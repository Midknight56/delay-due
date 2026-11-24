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
    #expect(cases.count == 26)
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
}
