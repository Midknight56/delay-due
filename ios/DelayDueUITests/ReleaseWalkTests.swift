import XCTest

@MainActor
final class ReleaseWalkTests: XCTestCase {
  func testTourSetupHomeAndMore() throws {
    let app = XCUIApplication()
    continueAfterFailure = false
    // A fresh data folder each run, so the walk starts at the tour on a used simulator too.
    app.launchArguments = ["-fresh"]
    app.launch()
    let more = app.buttons["tab.more"]

    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }

    let name = app.textFields["setup.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText("Walkthrough studio")

    let start = app.buttons["setup.start"]
    if !start.isHittable { app.swipeUp() }
    start.tap()
    XCTAssertTrue(app.staticTexts["Walkthrough studio"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["tab.home"].exists)

    more.tap()
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Link Google"].exists)
  }
}
