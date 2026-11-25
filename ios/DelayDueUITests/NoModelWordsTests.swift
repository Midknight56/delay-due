import XCTest

/// With no on device model, the Verdict and the Case row say why the airline's words cannot be read here: Cloud help
/// off, or on but closed (no settings check yet, offline, not allowed). Android NoModelPicturesTest, web case-review.
@MainActor
final class NoModelWordsTests: XCTestCase {
  override func setUp() { continueAfterFailure = false }

  private func confirmWords(_ scenario: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-seed", "-uiTest", scenario, "-modelMissing"]
    app.launch()
    let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ZZ123")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10), "no ZZ123 case row")
    row.tap()
    let words = app.buttons["case.words"]
    XCTAssertTrue(words.waitForExistence(timeout: 5))
    for _ in 0..<6 where !words.isHittable { app.swipeUp() }
    words.tap()
    let text = app.textViews["words.text"]
    XCTAssertTrue(text.waitForExistence(timeout: 5))
    text.tap()
    text.typeText("Crew scheduling error")
    let confirm = app.buttons["words.confirm"]
    for _ in 0..<6 where !confirm.isHittable { app.swipeUp() }
    confirm.tap()
    return app
  }

  /// PICS (TEST_RUNNER_PICS on xcodebuild) names a folder on the Mac for the receipt pictures.
  private func shot(_ app: XCUIApplication, _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["PICS"] else { return }
    try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appending(path: "\(name).png"))
  }

  private func verdictLine(_ app: XCUIApplication, _ name: String) -> String {
    let read = app.staticTexts["verdict.read"]
    XCTAssertTrue(read.waitForExistence(timeout: 10), "no Verdict line: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
    shot(app, "\(name)-verdict")
    return read.label
  }

  private func caseRowLine(_ app: XCUIApplication, _ words: String, _ name: String) -> Bool {
    let close = app.buttons["Close"]
    if close.waitForExistence(timeout: 5) { close.tap() }
    let found = app.staticTexts[words].waitForExistence(timeout: 5)
    shot(app, "\(name)-case")
    return found
  }

  func testCloudHelpOffSaysTurnItOn() {
    let app = confirmWords("letterCase")
    let words = "No model on this phone. Pick the class, or turn on Cloud help."
    XCTAssertEqual(verdictLine(app, "cloud-off"), words)
    XCTAssertTrue(caseRowLine(app, words, "cloud-off"), "the Case row does not say why")
  }

  func testCloudHelpOnButClosedSaysItCannotRunYet() {
    let app = confirmWords("cloudClosedCase")
    let words = "No model on this phone, and Cloud help cannot run yet. Pick the class, or see why on More."
    XCTAssertEqual(verdictLine(app, "cloud-closed"), words)
    XCTAssertTrue(caseRowLine(app, words, "cloud-closed"), "the Case row does not say why")
  }
}
