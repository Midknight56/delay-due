import Foundation
import Testing
@testable import DelayDue

@MainActor
struct WordsTests {
  @Test func theCloudRegionNamesComeFromTheSharedFile() {
    #expect(AppModel.countryName("TT") == "Trinidad and Tobago")
    #expect(AppModel.countryName("ZZ") == "Other")
  }

  @Test func theJobStatesUseTheLedgerWords() {
    #expect(S.t("wait.cloud", ["time": "3:00 PM"]) == "Waiting for the cloud. Next try 3:00 PM.")
    #expect(S.t("ledger.blocked") == "Sign in again")
  }

  @Test func theOfflineLetterWalkExpectsTheSharedNotice() throws {
    let notice = S.t("letter.short")
    #expect(notice == "The app wrote a short letter for you.")
    let root = StringsOnlyTests.sourceRoot.deletingLastPathComponent()
    let walk = try String(contentsOf: root.appending(path: "DelayDueUITests/CaseExtrasWalkTests.swift"), encoding: .utf8)
    #expect(walk.contains("app.staticTexts[\"\(notice)\"]"))
  }

  @Test func datesFollowTheClockAndUseTheCalendarDay() {
    let a = Date(timeIntervalSince1970: 1_700_000_000)
    let b = Date(timeIntervalSince1970: 1_900_000_000)
    #expect(Dates.today(a) == "2023-11-14")
    #expect(Dates.today(b) == "2030-03-17")
    #expect(Dates.medium("2030-02-30") == "2030-02-30")
  }

  @Test func theShellNameAndBytesUseTheStringTable() {
    #expect(AppInfo.name == S.t("app.name"))
    #expect(S.t("home.placeholder") == "Your workspace is ready.")
    #expect(Bytes.text(12) == "12 bytes")
  }
}
