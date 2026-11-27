import XCTest

/// DD-SCREENS-2 walks: the Flight sheet's check and paste, the Words sheet's read, and the Verdict ticket.
final class CaseSheetsTests: XCTestCase {
  /// A bad number keeps the sheet open with its line; a pasted booking fills the fields and says so; Save closes the
  /// sheet and the Case page shows the flight and what the verdict still needs.
  func testTheFlightSheetChecksPastesAndSaves() {
    let app = launch("-offline", "-seed")
    XCTAssertTrue(app.buttons["cases.new"].waitForExistence(timeout: 5))
    app.buttons["cases.new"].tap()
    app.buttons["case.flight"].tap()
    let number = app.textFields["flight.number"]
    XCTAssertTrue(number.waitForExistence(timeout: 5))
    number.tap()
    number.typeText("Z")
    tapDown(app, app.buttons["flight.save"])
    XCTAssertTrue(app.staticTexts["Enter a flight number with 2 to 8 letters or digits."].waitForExistence(timeout: 5))
    shot("S05-flight-error")
    app.swipeDown()
    app.buttons["flight.paste"].tap()
    let paste = app.textViews["flight.paste_text"]
    XCTAssertTrue(paste.waitForExistence(timeout: 5))
    paste.tap()
    paste.typeText("Booking Q4H7T2 flight AC123")
    app.buttons["flight.read_paste"].tap()
    XCTAssertTrue(app.staticTexts["Read from your paste"].waitForExistence(timeout: 5))
    XCTAssertEqual(number.value as? String, "AC123")
    shot("S05-flight-pasted")
    tapDown(app, app.buttons["flight.save"])
    XCTAssertTrue(app.staticTexts["sheet.title"].waitForNonExistence(timeout: 5), "saved and closed")
    XCTAssertTrue(app.buttons["case.flight"].label.contains("AC123"), app.buttons["case.flight"].label)
    XCTAssertTrue(app.buttons["case.verdict"].label.contains("Add the incident date, scheduled arrival, and actual arrival first."), app.buttons["case.verdict"].label)
    shot("S04-case-flight")
  }

  /// With no on device model, Paste booking says why and opens no paste box: the paste holds the booking code and names,
  /// so it is never sent to the cloud.
  func testPasteBookingWithNoModelSaysWhy() {
    let app = launch("-offline", "-seed", "-modelMissing")
    XCTAssertTrue(app.buttons["cases.new"].waitForExistence(timeout: 5))
    app.buttons["cases.new"].tap()
    app.buttons["case.flight"].tap()
    let paste = app.buttons["flight.paste"]
    XCTAssertTrue(paste.waitForExistence(timeout: 5))
    paste.tap()
    XCTAssertTrue(app.staticTexts["flight.no_model"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["flight.no_model"].label, "Reading a paste needs an on device model. Type the fields below.")
    XCTAssertFalse(app.textViews["flight.paste_text"].exists)
    shot("S05-flight-no-model")
  }

  @MainActor func testNoticeExplainsThePhoneControls() {
    let app = launch("-offline", "-seed", "-uiTest", "letterCase", "-openCase", "0", "-openSheet", "words")
    XCTAssertTrue(app.buttons["words.paste"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["words.type"].exists)
    XCTAssertFalse(app.buttons["Photo"].exists)
    XCTAssertTrue(app.staticTexts["Type or paste the words"].exists)
  }

  @MainActor func testSecondReaderWaitsForSignalBeforeAskingToSend() {
    let app = launch("-offline", "-seed", "-uiTest", "offlineReader", "-openCase", "0", "-openSheet", "verdict")
    let reader = app.buttons["verdict.second"]
    XCTAssertTrue(reader.waitForExistence(timeout: 5))
    tapDown(app, reader)
    XCTAssertTrue(app.staticTexts["Second reader waiting"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["up.send"].exists)
    app.buttons["test.reconnect"].tap()
    let send = app.buttons["up.send"]
    XCTAssertTrue(send.waitForExistence(timeout: 5))
    XCTAssertTrue(send.isEnabled)
    app.buttons["Not now"].firstMatch.tap()
    XCTAssertTrue(send.waitForNonExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Second reader waiting"].exists)
    XCTAssertTrue(reader.isEnabled)
  }

  @MainActor func testLetterBodyEditSurvivesClosingTheSheet() {
    let app = launch("-offline", "-seed", "-uiTest", "pictureCase", "-openCase", "0", "-openSheet", "letter")
    let write = app.buttons["letter.write"]
    XCTAssertTrue(write.waitForExistence(timeout: 5))
    write.tap()
    let edit = app.buttons["letter.edit"]
    tapDown(app, edit)
    let editor = app.textViews["letter.body"]
    XCTAssertTrue(editor.waitForExistence(timeout: 5))
    tapDown(app, editor)
    editor.typeText("\nPlease review my delayed flight.")
    tapDown(app, edit)
    let body = app.staticTexts["letter.body"]
    XCTAssertTrue(body.label.contains("Please review my delayed flight."))
    app.buttons["Close"].tap()
    let letter = app.buttons["case.letter"]
    XCTAssertTrue(letter.waitForExistence(timeout: 5))
    tapDown(app, letter)
    XCTAssertTrue(body.waitForExistence(timeout: 5))
    XCTAssertTrue(body.label.contains("Please review my delayed flight."))
  }

  @MainActor func testLedgerNamesFeaturesAndExplainsJobErrors() {
    let app = launch("-seed", "-uiTest", "ledgerWords", "-screen", "S22")
    let rawOrNamed = NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Claim letter:", "f6_letter:")
    XCTAssertTrue(app.descendants(matching: .any).matching(rawOrNamed).firstMatch.waitForExistence(timeout: 5))
    continueAfterFailure = true
    for name in ["Second reader", "Claim letter", "Read tariff", "Paste booking", "Notice reason"] {
      let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "\(name):")).firstMatch
      XCTAssertTrue(row.exists, name)
    }
    XCTAssertTrue(app.staticTexts["Last error: The cloud has reached its limit. Try again later."].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Last error: The cloud is busy. Try again later."].exists)
    XCTAssertFalse(app.staticTexts["Last error: rate_limited"].exists)
    XCTAssertFalse(app.staticTexts["Last error: server_busy"].exists)
    XCTAssertFalse(app.staticTexts["second_reader"].exists)
    XCTAssertFalse(app.staticTexts["f5_cards"].exists)
  }

  @MainActor func testSendHistoryNamesTheFeatures() {
    let app = launch("-seed", "-uiTest", "ledgerWords", "-screen", "S21")
    XCTAssertTrue(app.staticTexts["Claim letter"].waitForExistence(timeout: 5))
    continueAfterFailure = true
    XCTAssertTrue(app.staticTexts["Second reader"].exists)
    XCTAssertTrue(app.staticTexts["Read tariff"].exists)
  }

  /// The answered sample case: the notice is read on the device, the Verdict opens on its own with the ticket, Why shows
  /// the rule rows and Change answer offers every class.
  func testConfirmedWordsOpenTheVerdictTicket() {
    let app = launch("-offline", "-seed", "-seedCases")
    XCTAssertTrue(app.staticTexts["Cases"].waitForExistence(timeout: 5))
    app.buttons["Done"].tap()
    app.buttons["cases.row.answered"].tap()
    app.buttons["case.words"].tap()
    let words = app.textViews["words.text"]
    XCTAssertTrue(words.waitForExistence(timeout: 5))
    words.tap()
    words.typeText("Crew scheduling error")
    shot("S06-words")
    tapDown(app, app.buttons["words.confirm"])
    let amount = app.staticTexts["verdict.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10), "the Verdict sheet opens after the read")
    XCTAssertEqual(app.staticTexts["sheet.title"].label, "Verdict")
    XCTAssertEqual(amount.label, "Large $400 / Small $125")
    XCTAssertEqual(app.staticTexts["verdict.minutes"].label, "4 h 10 min late")
    XCTAssertTrue(app.staticTexts["The airline says: 'Crew scheduling error'. This reads as: within the airline's control."].exists)
    shot("S07-verdict")
    tapDown(app, app.buttons["verdict.why"])
    let rule = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Section ")).firstMatch
    XCTAssertTrue(rule.waitForExistence(timeout: 5), "Why shows the rule rows")
    shot("S07-verdict-why")
    app.swipeDown()
    tapDown(app, app.buttons["verdict.change"])
    for value in ["control", "safety", "outside", "not_stated"] {
      XCTAssertTrue(app.buttons["verdict.pick_\(value)"].waitForExistence(timeout: 5), value)
    }
    tapDown(app, app.buttons["verdict.pick_outside"])
    XCTAssertTrue(amount.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["No amount under section 19"].exists || amount.label.hasPrefix("No amount"), amount.label)
    app.buttons["Close"].tap()
    XCTAssertTrue(app.buttons["case.words"].label.contains("Notice confirmed"), app.buttons["case.words"].label)
    shot("S04-case-verdict")
  }

  func testTheClaimLetterUsesTheVerdictAndSavesTheSentDate() {
    let app = launch("-seed", "-uiTest", "letterCase")
    let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ZZ123")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    tapDown(app, row)
    tapDown(app, app.buttons["case.words"])
    let words = app.textViews["words.text"]
    XCTAssertTrue(words.waitForExistence(timeout: 5))
    words.tap()
    words.typeText("Crew scheduling error")
    tapDown(app, app.buttons["words.confirm"])
    XCTAssertTrue(app.staticTexts["verdict.amount"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.staticTexts["verdict.amount"].label, "$700")
    XCTAssertEqual(app.staticTexts["verdict.minutes"].label, "6 h 20 min late")
    app.buttons["Close"].tap()

    tapDown(app, app.buttons["case.letter"])
    let write = app.buttons["letter.write"]
    XCTAssertTrue(write.waitForExistence(timeout: 5))
    write.tap()
    XCTAssertTrue(app.staticTexts["Claim letter"].waitForExistence(timeout: 5))
    let payload = app.staticTexts["up.payload"]
    XCTAssertTrue(payload.exists)
    XCTAssertTrue(payload.label.contains("Crew scheduling error"))
    XCTAssertFalse(payload.label.contains("Ada Renter"))
    XCTAssertFalse(payload.label.contains("QXBRTM"))
    app.buttons["up.send"].tap()
    let body = app.staticTexts["letter.body"]
    XCTAssertTrue(body.waitForExistence(timeout: 5))
    XCTAssertTrue(body.label.contains("$700 under section 19(1)."))
    XCTAssertTrue(body.label.contains("Ada Renter"))
    XCTAssertFalse(body.label.contains("$900"))
    XCTAssertEqual(body.label.components(separatedBy: "19(1)").count, 2)
    XCTAssertEqual(app.staticTexts["letter.subject"].label, "Claim for QXBRTM")
    shot("S09-letter-claim")

    tapDown(app, app.buttons["letter.edit"])
    XCTAssertTrue(app.textViews["letter.body"].exists)
    tapDown(app, app.buttons["letter.edit"])
    tapDown(app, app.buttons["letter.copy"])
    XCTAssertTrue(app.staticTexts["Letter copied."].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["letter.share"].isEnabled)
    XCTAssertTrue(app.buttons["letter.pdf"].isEnabled)
    tapDown(app, app.buttons["reminders.mark_sent"])
    let sent = app.staticTexts["reminders.sent_on"]
    XCTAssertTrue(sent.waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["reminders.case_state"].label, "Sent")
    let format = DateFormatter()
    format.timeZone = .gmt
    format.dateStyle = .medium
    XCTAssertTrue(sent.label.contains(format.string(from: .now)), sent.label)
    let saved = sent.label
    app.buttons["Close"].tap()

    tapDown(app, app.buttons["case.reminders"])
    let reminderSent = app.staticTexts["reminders.sent_on"]
    XCTAssertTrue(reminderSent.waitForExistence(timeout: 5))
    XCTAssertEqual(reminderSent.label, saved)
    XCTAssertEqual(app.staticTexts["reminders.case_state"].label, "Sent")
    tapDown(app, app.buttons["Add to calendar"])
    let save = app.buttons["Save"]
    XCTAssertTrue(save.waitForExistence(timeout: 5))
    save.tap()
    XCTAssertTrue(save.waitForNonExistence(timeout: 10))
  }

  @MainActor func testLongLetterFitsAt320Points() {
    let app = launch("-offline", "-seed", "-uiTest", "narrowLetter", "-openCase", "0",
                     "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL")
    continueAfterFailure = true
    let viewport = app.descendants(matching: .any)["test.letter.viewport"]
    let share = app.buttons["letter.share"]
    XCTAssertTrue(share.waitForExistence(timeout: 5))
    let bounds = viewport.frame
    XCTAssertEqual(bounds.width, 320, accuracy: 1)
    let scroll = viewport.scrollViews.firstMatch
    let subject = app.staticTexts["letter.subject"]
    let body = app.staticTexts["letter.body"]
    let edit = app.buttons["letter.edit"]
    let copy = app.buttons["letter.copy"]
    let pdf = app.buttons["letter.pdf"]

    func assertWidth(_ element: XCUIElement) {
      XCTAssertTrue(element.exists, element.identifier)
      let frame = element.frame
      XCTAssertGreaterThan(frame.width, 0, element.identifier)
      XCTAssertGreaterThanOrEqual(frame.minX, bounds.minX - 1, element.identifier)
      XCTAssertLessThanOrEqual(frame.maxX, bounds.maxX + 1, element.identifier)
    }
    for field in [subject, body, share] { assertWidth(field) }
    XCTAssertTrue(body.label.contains("Ada Renter"))
    let subjectX = subject.frame.minX
    scroll.swipeLeft()
    XCTAssertEqual(subject.frame.minX, subjectX, accuracy: 1)

    for _ in 0..<12 where !pdf.isHittable { scroll.swipeUp() }
    for button in [edit, copy, pdf, share] { assertWidth(button) }
    XCTAssertLessThanOrEqual(edit.frame.maxY, copy.frame.minY, "Edit and Copy should stack at 320 points")
    XCTAssertLessThanOrEqual(copy.frame.maxY, pdf.frame.minY, "Copy and PDF should stack at 320 points")
    XCTAssertTrue(share.isHittable)

    tapDown(app, edit)
    let editor = app.textViews["letter.body"]
    XCTAssertTrue(editor.waitForExistence(timeout: 5))
    assertWidth(app.textFields["letter.subject"])
    assertWidth(editor)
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
