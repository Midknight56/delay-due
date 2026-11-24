import XCTest

/// With the keyboard up, every button a person can see on the screen takes the tap: nothing else (the tabs, a moved
/// layout) gets it. Each tap is also made with the keyboard down, and the two must agree.
@MainActor
final class KeyboardTapTests: XCTestCase {
  typealias Screen = (name: String, flags: [String], field: String?, reach: @MainActor (XCUIApplication) -> Void)

  /// Sheets with a text field, and the walk from a fresh launch to each one.
  private let screens: [Screen] = [
    ("S05 flight", ["-offline", "-seed"], "flight.number", { app in
      tapDown(app, app.buttons["cases.new"])
      tapDown(app, app.buttons["case.flight"])
    }),
    ("S05 paste", ["-offline", "-seed"], "flight.paste_text", { app in
      tapDown(app, app.buttons["cases.new"])
      tapDown(app, app.buttons["case.flight"])
      tapDown(app, app.buttons["flight.paste"])
    }),
    ("S06 words", ["-offline", "-seed", "-seedCases"], "words.text", { app in
      openAnswered(app)
      tapDown(app, app.buttons["case.words"])
    }),
    ("S08 evidence", ["-offline", "-seed", "-seedCases"], "Note", { app in
      openAnswered(app)
      tapDown(app, app.buttons["case.evidence"])
    }),
    ("S09 letter", ["-seed", "-uiTest", "letterCase"], "letter.subject", { app in
      let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ZZ123")).firstMatch
      _ = row.waitForExistence(timeout: 5)
      tapDown(app, row)
      // The letter needs the airline's words first.
      tapDown(app, app.buttons["case.words"])
      let words = app.textViews["words.text"]
      tapDown(app, words)
      words.typeText("Crew scheduling error")
      tapDown(app, app.buttons["words.confirm"])
      _ = app.staticTexts["verdict.amount"].waitForExistence(timeout: 10)
      app.buttons["Close"].tap()
      _ = app.staticTexts["sheet.title"].waitForNonExistence(timeout: 5)
      tapDown(app, app.buttons["case.letter"])
      tapDown(app, app.buttons["letter.write"])
      // The full letter goes through the send sheet first; Edit works only on it.
      tapDown(app, app.buttons["up.send"])
      _ = app.staticTexts["letter.body"].waitForExistence(timeout: 5)
      tapDown(app, app.buttons["letter.edit"])
    }),
  ]

  private func launch(_ flags: [String]) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-AppleLocale", "en_US"] + flags
    app.launch()
    return app
  }

  func testEveryButtonTakesTheTapWithTheKeyboardUp() throws {
    continueAfterFailure = true
    var checked = 0
    for screen in screens {
      let first = launch(screen.flags)
      screen.reach(first)
      guard focusField(first, screen.field) else {
        XCTFail("\(screen.name): no text field took focus")
        continue
      }
      let targets = visibleButtons(first)
      first.terminate()
      for target in targets {
        // The same tap with the keyboard down is the control: a lost tap answers there and not with the keyboard up.
        guard let down = try tapOnce(screen, target, keyboard: false),
              let up = try tapOnce(screen, target, keyboard: true) else { continue }
        if let upTab = up.tab, let downTab = down.tab {
          XCTAssertEqual(upTab, downTab, "\(screen.name): the tap on \(target) went to the tabs")
        }
        // A button whose only work is to open the keyboard has nothing left to do when the keyboard is up.
        let onlyOpensKeyboard = !down.keyboardBefore && down.keyboardAfter && up.keyboardAfter
        if down.changed && !onlyOpensKeyboard {
          XCTAssertTrue(up.changed, "\(screen.name): the tap on \(target) was lost with the keyboard up")
        }
        checked += 1
      }
    }
    XCTAssertGreaterThan(checked, 0)
    print("keyboard taps checked: \(checked)")
  }

  /// Launch, walk to the screen, focus the field when asked, and tap the button once. Nil when the button is not there
  /// to tap. Changed is true when the screen shows something new or the app left the front (a link, a system sheet).
  private func tapOnce(_ screen: Screen, _ target: String, keyboard: Bool) throws -> (changed: Bool, tab: String?, keyboardBefore: Bool, keyboardAfter: Bool)? {
    let app = launch(screen.flags)
    defer { app.terminate() }
    screen.reach(app)
    if keyboard {
      XCTAssertTrue(focusField(app, screen.field), "\(screen.name) \(target)")
    } else {
      _ = app.buttons.firstMatch.waitForExistence(timeout: 4)
    }
    let button = find(app, target)
    for _ in 0..<4 where button.exists && !button.isHittable && !keyboard { app.swipeUp() }
    guard button.exists, button.isHittable, button.isEnabled, !button.isSelected else { return nil }
    let before = try signature(app)
    let keyboardBefore = app.keyboards.firstMatch.exists
    button.tap()
    // Leave the screen time to answer the tap before reading it again.
    Thread.sleep(forTimeInterval: 0.8)
    guard app.state == .runningForeground, let after = try? signature(app) else { return (true, nil, keyboardBefore, false) }
    return (after != before, selectedTab(app), keyboardBefore, app.keyboards.firstMatch.exists)
  }

  /// Focus the screen's field (or the first one), and wait for the keyboard.
  private func focusField(_ app: XCUIApplication, _ id: String?) -> Bool {
    let field: XCUIElement
    if let id {
      // The text box itself, not a box around it that has the same name.
      let typed = app.textFields[id].exists ? app.textFields[id] : app.textViews[id]
      field = typed.waitForExistence(timeout: 5) ? typed : app.descendants(matching: .any).matching(identifier: id).firstMatch
    } else {
      field = app.textFields.firstMatch.waitForExistence(timeout: 4) ? app.textFields.firstMatch : app.textViews.firstMatch
    }
    guard field.exists else { return false }
    for _ in 0..<4 where !field.isHittable { app.swipeUp() }
    field.tap()
    return app.keyboards.firstMatch.waitForExistence(timeout: 4)
  }

  /// The buttons a person can tap now: enabled, not chosen already, hittable, not a tab and not a keyboard key. Named by
  /// identifier, or by label when there is none.
  private func visibleButtons(_ app: XCUIApplication) -> [String] {
    guard let tree = try? app.snapshot() else { return [] }
    var out: [String] = []
    func walk(_ node: XCUIElementSnapshot) {
      if node.elementType == .keyboard { return }
      if node.elementType == .button, node.isEnabled, !node.isSelected, !node.identifier.hasPrefix("tab."),
         node.identifier != "dictation" {
        let name = node.identifier.isEmpty ? "label:" + node.label : node.identifier
        if name != "label:", !out.contains(name) { out.append(name) }
      }
      node.children.forEach(walk)
    }
    walk(tree)
    return out.filter { find(app, $0).isHittable }
  }

  private func find(_ app: XCUIApplication, _ name: String) -> XCUIElement {
    name.hasPrefix("label:")
      ? app.buttons.matching(NSPredicate(format: "label == %@", String(name.dropFirst(6)))).firstMatch
      : app.buttons[name].firstMatch
  }

  private func selectedTab(_ app: XCUIApplication) -> String? {
    // The tab bar may hide while the keyboard is up: then no tab is selected on screen.
    let tab = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tab.' AND selected == true")).firstMatch
    return tab.exists ? tab.identifier : nil
  }

  /// What the screen shows, without positions, the keyboard or the tab bar (it hides with the keyboard): types, names,
  /// words, values and states.
  private func signature(_ app: XCUIApplication) throws -> String {
    var lines: [String] = []
    func walk(_ node: XCUIElementSnapshot) {
      if node.elementType == .keyboard || node.elementType == .tabBar || node.identifier.hasPrefix("tab.") { return }
      lines.append("\(node.elementType.rawValue)|\(node.identifier)|\(node.label)|\(String(describing: node.value))|\(node.isSelected)|\(node.isEnabled)")
      node.children.forEach(walk)
    }
    walk(try app.snapshot())
    return lines.joined(separator: "\n")
  }
}

@MainActor private func openAnswered(_ app: XCUIApplication) {
  _ = app.staticTexts["Cases"].waitForExistence(timeout: 5)
  app.buttons["Done"].tap()
  app.buttons["cases.row.answered"].tap()
}

@MainActor private func tapDown(_ app: XCUIApplication, _ element: XCUIElement) {
  _ = element.waitForExistence(timeout: 5)
  for _ in 0..<6 where !element.isHittable { app.swipeUp() }
  element.tap()
}
