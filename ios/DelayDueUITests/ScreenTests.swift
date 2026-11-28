import XCTest

@MainActor
final class ScreenTests: XCTestCase {
  func testMoreRendersTheCancelledGoogleLinkLine() {
    let app = launch("-seed", "-screen", "S19", "-uiTest", "cancelledLink")
    app.buttons["more.link_google"].tap()

    let error = app.staticTexts["more.link_cancelled"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertEqual(error.label, "Google sign in did not finish. Try again.")
  }

  func testTheGoogleLinkErrorLineRendersThePopupInstructions() {
    let app = launch("-seed", "-screen", "S19", "-uiTest", "blockedLink")
    app.buttons["more.link_google"].tap()

    let error = app.staticTexts["more.link_blocked"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertEqual(error.label, "Your browser closed the Google window. Allow popups for this site, then try again.")
  }

  func testASavedWorkspaceOpensHomeEvenWhenTheTourIsUnfinished() {
    let app = launch("-offline", "-uiTest", "savedWorkspace")

    assertHome(app, workspace: "Studio")
    XCTAssertFalse(app.buttons["Skip"].exists)
    XCTAssertFalse(app.staticTexts["Your workspace"].exists)
  }

  func testFinishingTheTourWithAWorkspaceShowsHome() {
    let app = launch("-offline", "-uiTest", "finishTour")
    XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 5))
    app.buttons["test.finish-tour"].tap()

    assertHome(app, workspace: "Studio")
    XCTAssertFalse(app.staticTexts["Your workspace"].exists)
  }

  func testBothWorkspacesAndTheChoiceNotesFitInOrderOnA320PointScreen() {
    let app = launch("-offline", "-uiTest", "clashCard", "-AppleLocale", "en_US")
    let viewport = app.descendants(matching: .any)["test.clash.viewport"]
    XCTAssertTrue(viewport.waitForExistence(timeout: 5))
    let bounds = viewport.frame
    XCTAssertEqual(bounds.width, 320, accuracy: 1)
    XCTAssertEqual(bounds.height, 568, accuracy: 1)

    let expected = [
      "Account in use",
      "This device",
      "120 records, saved Nov 20, 2026",
      "Your account",
      "4321 records, saved Nov 18, 2026",
      "Use account workspace",
      "This device's workspace is saved in Older workspaces. Then the account workspace opens.",
      "Keep this workspace",
      "Nothing changes. This device keeps its own workspace.",
    ]
    // At accessibility text sizes the card is taller than the screen: it scrolls, and each row scrolls in whole.
    let largest = ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1"
    var previous: XCUIElement?
    for label in expected {
      let element = viewport.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
      XCTAssertTrue(element.exists, label)
      if largest {
        for _ in 0..<12 where !bounds.insetBy(dx: -1, dy: -1).contains(element.frame) {
          let start = viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
          start.press(forDuration: 0.05, thenDragTo: viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        }
      }
      let frame = element.frame
      XCTAssertFalse(frame.isEmpty, label)
      XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(frame), "\(label): \(frame) must fit in \(bounds)")
      // Both frames are read after any scroll, so the order holds at every text size.
      if let previous { XCTAssertGreaterThanOrEqual(frame.minY, previous.frame.maxY - 1, "\(label) follows the previous row") }
      previous = element
    }
  }

  /// At the largest text the send sheet's chips cut their words ("gemi..."): each chip wraps and keeps all of them.
  func testTheSendSheetChipsKeepTheirWordsAtTheLargestText() throws {
    let app = launch("-uiTest", "imageSend", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
    let chip = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", ShellNames.longModel)).firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: 5))
    XCTAssertLessThanOrEqual(chip.frame.maxX, app.frame.maxX)
    // Each part of the name shows, in order: a cut chip ends early ("testmodelwit").
    let read = try readLines(chip, in: app).joined().lowercased()
    var rest = read[...]
    for part in ShellNames.longModel.split(separator: "-") {
      guard let found = rest.range(of: part) else { return XCTFail("\(part) is missing: the chip reads \(read)") }
      rest = rest[found.upperBound...]
    }
  }

  func testTheArchivedWorkspaceOpensFromOlderWorkspacesAfterSwitchingAccounts() {
    let app = launch("-screen", "S19", "-uiTest", "accountWorkspace")
    app.buttons["more.link_google"].tap()
    let useAccount = app.buttons.matching(NSPredicate(format: "label == %@", "Use account workspace")).firstMatch
    XCTAssertTrue(useAccount.waitForExistence(timeout: 5))
    useAccount.tap()
    XCTAssertTrue(useAccount.waitForNonExistence(timeout: 5))
    app.buttons["tab.home"].tap()
    assertHome(app, workspace: "Account studio")

    app.buttons["tab.more"].tap()
    app.buttons["Older workspaces"].tap()
    let title = app.staticTexts["Older workspaces"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "older.")).firstMatch
    XCTAssertTrue(row.exists)
    XCTAssertTrue(row.label.contains("This device's studio"))
    XCTAssertTrue(row.label.contains("1 record"), row.label)
    row.tap()
    app.buttons["restore.open"].tap()

    assertHome(app, workspace: "This device's studio")
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  /// With no model, Check again checks again and then says so under the button; before, the press showed nothing.
  func testCheckAgainWithNoModelSaysItIsStillMissing() {
    let app = launch("-offline", "-seed", "-screen", "S20", "-modelMissing")
    let check = app.buttons["Check again"]
    XCTAssertTrue(check.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["gate.still_none"].exists)
    check.tap()
    XCTAssertTrue(app.staticTexts["gate.still_none"].waitForExistence(timeout: 5), "Check again did nothing a person can see")
    XCTAssertEqual(app.staticTexts["gate.still_none"].label, "Checked just now: still no on device model.")
    shot("S20-check-again-no-model")
  }

  func testAnUnreportedAnswerShowsOnlyTheUnknownChip() {
    let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", "unknownSource")
    runModelProbe(app)

    XCTAssertTrue(app.staticTexts["Source not reported"].exists)
    XCTAssertFalse(app.staticTexts["On this device"].exists)
    XCTAssertFalse(app.staticTexts["In the cloud"].exists)
  }

  func testLedgerShowsTheNoteOnlyForAnUnreportedAnswer() {
    for (scenario, deviceCount, unreported) in [("deviceSource", 1, false), ("unknownSource", 0, true)] {
      let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", scenario)
      runModelProbe(app)
      app.buttons["Back"].tap()
      let ledger = app.buttons["bar.sync"]
      XCTAssertTrue(ledger.waitForExistence(timeout: 5))
      ledger.tap()

      let rowLabel = "Model check: \(deviceCount) on this device, 0 in the cloud, 0 waiting, 0 rejected by checks"
      let row = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", rowLabel)).firstMatch
      XCTAssertTrue(row.waitForExistence(timeout: 5))
      let explanation = "An answer with no reported source counts in none of the columns."
      if unreported {
        XCTAssertTrue(app.staticTexts["Source not reported. \(explanation)"].waitForExistence(timeout: 5))
      } else {
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label ENDSWITH %@", explanation)).firstMatch.exists)
      }
      app.terminate()
    }
  }

  func testTryItShowsPlainAnswer() {
    let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", "markedAnswer")
    runModelProbe(app, expected: "1. Circle")
  }

  func testAReportedSideStillShowsItsOwnChip() {
    for (scenario, words) in [("deviceSource", "On this device"), ("cloudSource", "In the cloud")] {
      let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", scenario)
      runModelProbe(app)
      XCTAssertTrue(app.staticTexts[words].exists, words)
      app.terminate()
    }
  }

  func testTheLocalPrivacyPageRendersItsTitleAndExplanation() {
    let app = launch("-offline", "-seed", "-screen", "privacy")
    XCTAssertTrue(app.staticTexts["Privacy"].waitForExistence(timeout: 5))
    let explanation = "Your workspace stays on this device unless you enable sync. You can review model sends in What goes up and remove your data from More."
    let body = app.staticTexts.matching(NSPredicate(format: "label == %@", explanation)).firstMatch
    XCTAssertTrue(body.exists)
  }

  func testTheStatusChipSaysOfflineWithNoSignal() {
    let app = launch("-offline", "-seed")
    XCTAssertTrue(app.staticTexts["Offline"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["0 bars"].exists)
    shot("shell-chip-offline")
  }

  /// A picture never goes up unseen: the send sheet shows it with its size, and Send waits for the image tick.
  func testAPictureSendShowsThePictureAndWaitsForTheTick() {
    let app = launch("-uiTest", "imageSend")
    let picture = app.images["up.image"]
    XCTAssertTrue(picture.waitForExistence(timeout: 5), "the picture is shown")
    XCTAssertTrue(app.staticTexts["120 x 80"].exists, "its size is shown")
    let send = app.buttons["up.send"]
    XCTAssertFalse(send.isEnabled, "Send waits for the tick")
    let tick = app.switches["up.image_tick"]
    XCTAssertTrue(tick.exists)
    XCTAssertEqual(tick.label, "I checked this image. It has no personal or confidential content.")
    tick.switches.firstMatch.tap()
    XCTAssertTrue(send.waitForExistence(timeout: 2) && send.isEnabled, "the tick lets Send go")
    shot("shell-send-picture")
  }

  func testHeaderChipsNeverCutTheirWordsWithALongName() {
    let app = launch("-offline", "-uiTest", "topBars")
    let idealSignal = app.descendants(matching: .any)["test.ideal.signal"]
    let idealSync = app.descendants(matching: .any)["test.ideal.sync"]
    XCTAssertTrue(idealSignal.waitForExistence(timeout: 5))
    for width in ["360", "375", "402", "longTitle"] {
      let bar = app.descendants(matching: .any)["test.bar.\(width)"]
      XCTAssertTrue(bar.exists, "\(width)")
      let title = bar.descendants(matching: .any)["bar.title"]
      let signal = bar.descendants(matching: .any)["bar.signal"]
      let sync = bar.descendants(matching: .any)["bar.sync"]
      XCTAssertTrue(title.exists && signal.exists && sync.exists, "\(width): title and both chips are shown")
      XCTAssertEqual(signal.frame.width, idealSignal.frame.width, accuracy: 1, "\(width): signal chip is cut")
      XCTAssertEqual(sync.frame.width, idealSync.frame.width, accuracy: 1, "\(width): sync chip is cut")
      for (a, b) in [(title, signal), (title, sync), (signal, sync)] {
        XCTAssertFalse(a.frame.intersects(b.frame), "\(width): \(a.identifier) overlaps \(b.identifier)")
      }
      for part in [title, signal, sync] {
        XCTAssertTrue(bar.frame.insetBy(dx: -1, dy: -1).contains(part.frame), "\(width): \(part.identifier) is outside the bar")
      }
      // Chips that cannot sit side by side move down whole: one above the other, never cut.
      if signal.frame.maxX + 1 > sync.frame.minX && signal.frame.minY < sync.frame.minY {
        XCTAssertGreaterThanOrEqual(sync.frame.minY, signal.frame.maxY - 1, "\(width): stacked chips overlap")
      }
    }
    // The title too long for a row ends in an ellipsis inside the bar; its full text stays its accessible label.
    let long = app.descendants(matching: .any)["test.bar.longTitle"].descendants(matching: .any)["bar.title"]
    XCTAssertEqual(long.label, "Delay Due for the Night Shift Team")
    shot("shell-header-long-name")
  }

  /// S02: Canada, its rule name and CAD are fixed; Start saves the one workspace and opens the empty Cases list.
  func testSetupShowsTheCanadaPackAndOpensTheEmptyCases() {
    let app = launch("-offline")
    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }
    XCTAssertTrue(app.staticTexts["Set up Delay Due"].waitForExistence(timeout: 5))
    for words in ["Rule pack", "Canada", "Air Passenger Protection Regulations", "Currency", "CAD"] {
      XCTAssertTrue(app.staticTexts[words].exists, words)
    }
    XCTAssertFalse(app.textFields["setup.name"].exists, "no name to type")
    shot("S02-setup")
    app.buttons["setup.start"].tap()
    XCTAssertTrue(app.staticTexts["Cases"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["No open cases yet."].exists)
    XCTAssertTrue(app.staticTexts["Delay Due"].exists, "the bar names the workspace")
    shot("S03-cases-empty")
  }

  /// S03 to S10: New delay opens the case with its six blocks in order, each opens its own titled sheet.
  func testNewDelayOpensTheCaseAndEachBlockOpensItsSheet() {
    let app = launch("-offline", "-seed")
    let new = app.buttons["cases.new"]
    XCTAssertTrue(new.waitForExistence(timeout: 5))
    new.tap()
    XCTAssertTrue(app.staticTexts["Case"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Flight number pending"].exists)
    XCTAssertTrue(app.staticTexts["Date pending"].exists)
    let titles = ["Flight", "Airline's words", "Verdict", "Evidence", "Letter", "Reminders"]
    var previous: XCUIElement?
    for (part, title) in zip(["flight", "words", "verdict", "evidence", "letter", "reminders"], titles) {
      let block = app.buttons["case.\(part)"]
      if !block.isHittable { app.swipeUp() }
      XCTAssertTrue(block.exists, part)
      let status = ["verdict": "Add the flight number, incident date, scheduled arrival, and actual arrival first.",
                    "evidence": "No evidence yet", "reminders": "No reminders due"][part] ?? "Not filled yet"
      XCTAssertTrue(block.label.contains(title) && block.label.contains(status), block.label)
      // Both frames are read after any swipe, so the order holds at every text size.
      if let previous { XCTAssertGreaterThanOrEqual(block.frame.minY, previous.frame.maxY - 1, "\(part) follows the block before it") }
      previous = block
    }
    app.swipeDown()
    shot("S04-case")
    for (part, title) in zip(["flight", "words", "verdict", "evidence", "letter", "reminders"], titles) {
      let block = app.buttons["case.\(part)"]
      if !block.isHittable { app.swipeUp() }
      block.tap()
      let heading = app.staticTexts["sheet.title"]
      XCTAssertTrue(heading.waitForExistence(timeout: 5), part)
      XCTAssertEqual(heading.label, title)
      shot("S\(5 + titles.firstIndex(of: title)!)-\(part)")
      app.buttons["Close"].tap()
      XCTAssertTrue(heading.waitForNonExistence(timeout: 5), part)
    }
    app.buttons["case.back"].tap()
    XCTAssertTrue(app.buttons["cases.new"].waitForExistence(timeout: 5))
    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cases.row.")).firstMatch
    XCTAssertTrue(row.exists)
    XCTAssertTrue(row.label.contains("Flight number pending") && row.label.contains("Draft"), row.label)
  }

  /// An answered case leaves Open and shows under Done with its flight, date and state.
  func testAnAnsweredCaseShowsOnlyUnderDone() {
    let app = launch("-offline", "-seed", "-seedCases")
    XCTAssertTrue(app.staticTexts["Cases"].waitForExistence(timeout: 5))
    let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cases.row."))
    XCTAssertEqual(rows.count, 1)
    XCTAssertTrue(rows.firstMatch.label.contains("Draft"), rows.firstMatch.label)
    shot("S03-cases-open")
    app.buttons["Done"].tap()
    XCTAssertTrue(app.buttons["cases.row.answered"].waitForExistence(timeout: 5))
    XCTAssertEqual(rows.count, 1)
    let label = app.buttons["cases.row.answered"].label
    for words in ["AC123", "Oct 4, 2026", "Answered"] { XCTAssertTrue(label.contains(words), label) }
    shot("S03-cases-done")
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

  private func assertHome(_ app: XCUIApplication, workspace: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(app.staticTexts[workspace].waitForExistence(timeout: 5), file: file, line: line)
    let home = app.buttons["tab.home"]
    XCTAssertEqual(home.label, "Home", file: file, line: line)
    XCTAssertTrue(home.isSelected, file: file, line: line)
  }

  private func runModelProbe(_ app: XCUIApplication, expected: String = "A short answer from the model.",
                             file: StaticString = #filePath, line: UInt = #line) {
    let probe = app.buttons["gate.try"]
    XCTAssertTrue(probe.waitForExistence(timeout: 5), file: file, line: line)
    probe.tap()
    let answer = app.staticTexts["gate.result"]
    XCTAssertTrue(answer.waitForExistence(timeout: 5), file: file, line: line)
    if let d = ProcessInfo.processInfo.environment["PICS"], !d.isEmpty { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d).appending(path: "answer.png")) }
    XCTAssertEqual(answer.label, expected, file: file, line: line)
  }
}

/// Names the shell test scenarios show, shared with the app's ShellTestScenario.
enum ShellNames {
  static let longModel = "test-model-with-a-long-name"
}
