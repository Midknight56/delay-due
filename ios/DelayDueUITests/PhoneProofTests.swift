import UIKit
import XCTest

/// On-device model proofs for a cabled iPhone or iPad.
@MainActor
final class PhoneProofTests: XCTestCase {
  private func shot(_ app: XCUIApplication, _ name: String) throws {
    let screen = XCUIScreen.main.screenshot()
    let image = try XCTUnwrap(screen.image.cgImage)
    let frame = app.windows.firstMatch.frame
    let scale = UIScreen.main.scale
    let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    let crop = frame.applying(CGAffineTransform(scaleX: scale, y: scale)).integral.intersection(bounds)
    let attachment: XCTAttachment
    if crop == bounds {
      attachment = XCTAttachment(screenshot: screen)
    } else {
      let window = try XCTUnwrap(image.cropping(to: crop), "App window is outside the screen capture: \(frame)")
      attachment = XCTAttachment(image: UIImage(cgImage: window))
    }
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func chip(_ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'On this device'")).firstMatch
  }

  private func type(_ app: XCUIApplication, _ id: String, _ text: String) {
    let f = app.textFields[id].exists ? app.textFields[id] : app.textViews[id]
    XCTAssertTrue(f.waitForExistence(timeout: 20), "no field \(id): \(app.staticTexts.allElementsBoundByIndex.prefix(10).map(\.label))")
    f.tap()
    f.typeText(text)
  }

  private func tap(_ app: XCUIApplication, _ id: String) {
    let b = app.buttons[id]
    XCTAssertTrue(b.waitForExistence(timeout: 20), "no button \(id): \(app.staticTexts.allElementsBoundByIndex.prefix(10).map(\.label))")
    b.tap()
  }

  /// The airline's words are read on this device only (S06Words.swift). The Verdict has no side chip by design (the
  /// side shows on the Ledger), so the proof is the Verdict amount with the Offline header chip.
  func testOneAnswerOnThisPhone() throws {
    let useFake = ProcessInfo.processInfo.environment["PHONE_FAKE"] == "1"
    #if targetEnvironment(simulator)
    guard useFake else {
      throw XCTSkip("The real on-device model needs a physical device. Use PHONE_FAKE=1 for scripted answers.")
    }
    #endif
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-offline", "-seed", "-seedCases"]
    // PHONE_FAKE=1 (TEST_RUNNER_PHONE_FAKE on xcodebuild) checks the tap path on a simulator with scripted answers.
    if useFake { app.launchArguments.append("-fakeModel") }
    app.launch()
    _ = app.staticTexts["Cases"].waitForExistence(timeout: 10)
    if app.buttons["Done"].exists { app.buttons["Done"].tap() }
    tap(app, "cases.row.answered")
    let w = app.buttons["case.words"]
    XCTAssertTrue(w.waitForExistence(timeout: 10))
    for _ in 0..<6 where !w.isHittable { app.swipeUp() }
    w.tap()
    type(app, "words.text", "Crew scheduling error")
    tap(app, "words.confirm")
    let amount = app.staticTexts["verdict.amount"]
    let ok = amount.waitForExistence(timeout: 120)
    try shot(app, "P01-verdict")
    XCTAssertTrue(ok, "no Verdict amount: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
    XCTAssertTrue(app.staticTexts["Offline"].firstMatch.exists, "the header chip does not say Offline")
  }

  func testTryItOnThisPhone() throws {
    let useFake = ProcessInfo.processInfo.environment["PHONE_FAKE"] == "1"
    #if targetEnvironment(simulator)
    guard useFake else {
      throw XCTSkip("The real on-device model needs a physical device. Use PHONE_FAKE=1 for scripted answers.")
    }
    #endif
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-offline", "-seed", "-screen", "S20"]
    // PHONE_FAKE=1 (TEST_RUNNER_PHONE_FAKE on xcodebuild) checks the tap path on a simulator with scripted answers.
    if useFake { app.launchArguments.append("-fakeModel") }
    app.launch()
    tap(app, "gate.try")
    let ok = chip(app).waitForExistence(timeout: 120)
    try shot(app, "P02-try-it")
    XCTAssertTrue(ok, "no On this device chip: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
  }
}
