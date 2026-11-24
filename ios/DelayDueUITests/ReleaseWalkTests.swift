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

    let start = app.buttons["setup.start"]
    XCTAssertTrue(start.waitForExistence(timeout: 5))
    if !start.isHittable { app.swipeUp() }
    start.tap()
    XCTAssertTrue(app.staticTexts["Cases"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["tab.home"].exists)

    // A reinstall keeps the keychain, not the app's files: the last install's sign in must not raise a sync clash over
    // this new setup (there is no account version to take).
    XCTAssertFalse(app.descendants(matching: .any)["conflict.sheet"].firstMatch.waitForExistence(timeout: 15), "a sync clash sheet after a fresh setup")

    more.tap()
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Link Google"].exists)

    // Link Google opens Google's sign in. A build with no return address for it stops the app right here.
    app.buttons["Link Google"].tap()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let cancel = springboard.buttons["Cancel"]
    if cancel.waitForExistence(timeout: 5) { cancel.tap() }
    sleep(1)
    XCTAssertNotEqual(app.state, .notRunning, "the app stopped at Link Google")
    XCTAssertTrue(app.buttons["tab.more"].waitForExistence(timeout: 5))
  }
}
