import UIKit
import XCTest

@MainActor
final class IPadTopScreenTests: XCTestCase {
  func testHomeClearsTheIPadWindowControls() throws {
    let app = try launch("-screen", "S3")
    XCTAssertTrue(app.staticTexts["Cases"].waitForExistence(timeout: 5))
    try check("Home (Cases)", app.staticTexts["bar.title"], in: app)
  }

  func testMoreClearsTheIPadWindowControls() throws {
    let app = try launch("-screen", "S19")
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    try check("More", app.staticTexts["bar.title"], in: app)
  }

  func testLedgerClearsTheIPadWindowControls() throws {
    let app = try launch("-screen", "S22")
    try check("Ledger", app.buttons["Back"].firstMatch, in: app)
  }

  func testFlightSheetClearsTheIPadWindowControls() throws {
    let app = try launch("-seedCases", "-openCase", "0", "-openSheet", "flight")
    XCTAssertTrue(app.staticTexts["sheet.title"].waitForExistence(timeout: 5))
    try check("Flight sheet", app.buttons["Close"].firstMatch, in: app)
  }

  func testSyncSheetClearsTheIPadWindowControls() throws {
    let app = try launch("-screen", "S19")
    let sync = app.buttons["Sync my data"]
    XCTAssertTrue(sync.waitForExistence(timeout: 5))
    if !sync.isHittable { app.scrollViews["more.scroll"].swipeUp() }
    sync.tap()
    try check("Sync confirmation sheet", app.buttons["Cancel"].firstMatch, in: app)
  }

  private func launch(_ flags: String...) throws -> XCUIApplication {
    #if targetEnvironment(simulator)
    // The app can report the phone idiom on iPad in compatibility mode.
    let isPad = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]?.hasPrefix("iPad") == true
      || UIDevice.current.userInterfaceIdiom == .pad
    #else
    let isPad = UIDevice.current.userInterfaceIdiom == .pad
    #endif
    try XCTSkipUnless(isPad, "Window controls are tested on iPad.")
    continueAfterFailure = false

    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-seed", "-AppleLanguages", "(en)"] + flags
    app.launch()
    return app
  }

  private func check(_ name: String, _ element: XCUIElement, in app: XCUIApplication) throws {
    XCTAssertTrue(element.waitForExistence(timeout: 5), "\(name): top element is missing.")
    let window = app.windows.firstMatch
    XCTAssertTrue(window.exists, "\(name): app window is missing.")
    let windowFrame = window.frame
    let elementFrame = element.frame
    try attachWindowScreenshot(name, of: app, to: self)
    XCTAssertFalse(elementFrame.isEmpty, "\(name): empty top element frame \(elementFrame).")
    XCTAssertTrue(windowFrame.contains(elementFrame), "\(name): top element \(elementFrame) is outside window \(windowFrame).")
    let controls = CGRect(x: windowFrame.minX, y: windowFrame.minY, width: 72, height: 84)
    XCTAssertFalse(elementFrame.intersects(controls), "\(name): top element \(elementFrame) overlaps window controls \(controls).")
  }
}
