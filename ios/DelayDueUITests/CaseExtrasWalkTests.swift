import XCTest

/// DD-SCREENS-3 walks: a note saved as evidence shows in the list and on the Case page, Reminders shows the claim date
/// for the answered sample, and More opens the Rule pack with its version and rule rows.
final class CaseExtrasWalkTests: XCTestCase {
  func testEvidenceAndRemindersOnTheAnsweredCase() {
    let app = launch("-offline", "-seed", "-seedCases")
    XCTAssertTrue(app.staticTexts["Cases"].waitForExistence(timeout: 5))
    app.buttons["Done"].tap()
    app.buttons["cases.row.answered"].tap()
    tapDown(app, app.buttons["case.evidence"])
    XCTAssertTrue(app.staticTexts["No evidence yet"].waitForExistence(timeout: 5))
    let note = app.textViews["Note"]
    XCTAssertTrue(note.exists)
    note.tap()
    note.typeText("Gate agent said crew was late")
    tapDown(app, app.buttons["evidence.add_note"])
    XCTAssertTrue(app.staticTexts["Gate agent said crew was late"].waitForExistence(timeout: 5))
    shot("S08-evidence")
    app.buttons["Close"].tap()
    XCTAssertTrue(app.buttons["case.evidence"].label.contains("1 evidence entry"), app.buttons["case.evidence"].label)
    tapDown(app, app.buttons["case.reminders"])
    XCTAssertTrue(app.staticTexts["Claim by"].waitForExistence(timeout: 5))
    shot("S10-reminders-answered")
    app.buttons["Close"].tap()
    shot("S04-case-extras")
  }

  func testMoreOpensTheRulePack() {
    let app = launch("-offline", "-seed")
    XCTAssertTrue(app.buttons["tab.more"].waitForExistence(timeout: 5))
    app.buttons["tab.more"].tap()
    tapDown(app, app.buttons["Rule pack"])
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Version ")).firstMatch
      .waitForExistence(timeout: 5))
    let section = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Section 19(1)(a)")).firstMatch
    XCTAssertTrue(section.exists, "the section keeps its lower case letters")
    shot("S11-pack")
    app.buttons["Load your airline's tariff"].tap()
    XCTAssertTrue(app.buttons["Tariff file"].waitForExistence(timeout: 5))
    shot("S11-pack-load")
    app.buttons["Back"].firstMatch.tap()
    XCTAssertTrue(app.buttons["tab.more"].waitForExistence(timeout: 5))
  }

  func testTheOfflineShortLetterWithNoQuoteBlocksExport() {
    let app = launch("-offline", "-seed", "-uiTest", "letterCase", "-modelMissing")
    let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ZZ123")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    tapDown(app, row)
    tapDown(app, app.buttons["case.words"])
    let words = app.textViews["words.text"]
    XCTAssertTrue(words.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Photo"].exists)
    words.tap()
    words.typeText("The flight arrived late.")
    tapDown(app, app.buttons["words.confirm"])
    XCTAssertTrue(app.staticTexts["Cannot tell. Pick the class yourself."].waitForExistence(timeout: 10))
    app.buttons["Close"].tap()

    tapDown(app, app.buttons["case.letter"])
    let write = app.buttons["letter.write"]
    XCTAssertTrue(write.waitForExistence(timeout: 5))
    write.tap()
    XCTAssertTrue(app.staticTexts["The app wrote a short letter for you."].waitForExistence(timeout: 5))
    shot("S09-letter-offline")
    XCTAssertTrue(app.staticTexts["Check the amount on Verdict."].exists)
    XCTAssertTrue(app.staticTexts["Check the section on Verdict."].exists)
    for key in ["letter.copy", "letter.share", "letter.pdf"] {
      let button = app.buttons[key]
      XCTAssertTrue(button.exists)
      XCTAssertFalse(button.isEnabled)
    }
    let body = app.staticTexts["letter.body"]
    let showsTemplate = body.exists && body.label.contains("{{")
    tapDown(app, app.buttons["letter.open_verdict"])
    XCTAssertTrue(app.staticTexts["Cannot tell. Pick the class yourself."].waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["sheet.title"].label, "Verdict")
    XCTAssertFalse(showsTemplate)
  }

  private func tapDown(_ app: XCUIApplication, _ element: XCUIElement) {
    // A button under an open keyboard still reads as hittable, and the tap lands on a key: scroll it clear first.
    let keyboard = app.keyboards.firstMatch
    for _ in 0..<6 where !element.isHittable || (keyboard.exists && element.frame.maxY > keyboard.frame.minY) { app.swipeUp() }
    element.tap()
  }

  private func shot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func launch(_ flags: String...) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel"] + flags
    // LARGEST_TEXT=1 (TEST_RUNNER_LARGEST_TEXT on xcodebuild) runs the walk at the largest accessibility text size.
    if ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1" {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    app.launch()
    return app
  }
}
