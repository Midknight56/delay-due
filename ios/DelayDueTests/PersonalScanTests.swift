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
