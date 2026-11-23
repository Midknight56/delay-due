import Foundation
import Testing
@testable import DelayDue

/// KIT-TOUR on iOS: the tour reads the app's own lines (app.tour.1 to 3, title and line) and falls back to the shell's
/// line card by card, as web and Android.
@MainActor
struct TourWordsTests {
  static let shell = WordTable(table: [
    "tour.1.title": "Welcome", "tour.1.line": "Shell one", "tour.2.title": "Two", "tour.2.line_model": "Shell model",
    "tour.2.line_none": "Shell none", "tour.3.title": "Three", "tour.3.line": "Shell three",
  ])

  @Test func theAppsOwnLinesWinCardByCard() {
    var words = Self.shell.table
    words["app.tour.1.title"] = "Count your hours"
    words["app.tour.1.line"] = "Log each shift."
    let w = WordTable(table: words)
    #expect(Tour.title(1, in: w) == "Count your hours")
    #expect(Tour.line(1, model: true, in: w) == "Log each shift.")
    #expect(Tour.title(3, in: w) == "Three")
    #expect(Tour.line(3, model: true, in: w) == "Shell three")
  }

  @Test func cardTwoTakesTheAppLineAndItsOwnModelLinesWin() {
    var words = Self.shell.table
    #expect(Tour.line(2, model: true, in: WordTable(table: words)) == "Shell model")
    #expect(Tour.line(2, model: false, in: WordTable(table: words)) == "Shell none")
    words["app.tour.2.line"] = "App line"
    #expect(Tour.line(2, model: true, in: WordTable(table: words)) == "App line")
    #expect(Tour.line(2, model: false, in: WordTable(table: words)) == "App line")
    words["app.tour.2.line_none"] = "App none"
    #expect(Tour.line(2, model: false, in: WordTable(table: words)) == "App none")
    #expect(Tour.line(2, model: true, in: WordTable(table: words)) == "App line")
  }

  /// An app must give at least its first tour line; the shell itself has none.
  @Test func anAppDefinesItsFirstTourLine() throws {
    let url = Rig.sharedURL.appending(path: "tables/strings.domain.en.json")
    let domain = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))) ?? [:]
    if AppInfo.isShell(shared: Rig.sharedURL) {
      #expect(domain["app.tour.1.line"] == nil)
    } else {
      #expect(domain["app.tour.1.line"]?.isEmpty == false, "strings.domain.en.json needs app.tour.1.line")
    }
  }
}
