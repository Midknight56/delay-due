import XCTest

/// Release smoke, run on the Release build from a fresh install with RELEASE_CRAWL=1: the first run screens, then every
/// tab, every button on it and every button one screen under it. A field on a screen gets text before its buttons are
/// tapped. Red when the app stops running after a tap. Buttons that delete, reset or sign out are left alone so the
/// walk keeps its workspace.
@MainActor
final class ReleaseCrawlTests: XCTestCase {
  let app = XCUIApplication()
  nonisolated(unsafe) static let risky = #/(?i)delete|erase|reset|remove|sign out|clear|forget|wipe|close account|restore/#
  nonisolated(unsafe) static let onward = #/(?i)^(skip|get started|start|continue|next|done|ok|allow|not now|use|save|got it|agree|begin|create|finish)/#

  func testEveryTabAndTheScreensUnderIt() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["RELEASE_CRAWL"] != "1", "Release smoke only")
    continueAfterFailure = true
    app.launch()
    XCTAssertTrue(firstRun(), "the first run did not reach the tabs:\n\(app.debugDescription)")
    var taps = 0
    var crashes: [String] = []
    var screens: Set<String> = []
    for tab in tabNames() {
      let top = open([tab])
      screens.insert(tab)
      for first in top.prefix(14) {
        let under = open([tab, first])
        taps += 1
        if app.state == .notRunning { crashes.append("\(tab) > \(first)"); continue }
        screens.insert("\(tab) > \(first)")
        for second in under.filter({ !top.contains($0) }).prefix(8) {
          _ = open([tab, first, second])
          taps += 1
          if app.state == .notRunning { crashes.append("\(tab) > \(first) > \(second)") }
        }
      }
    }
    print("release crawl: \(taps) taps, \(screens.count) screens, crashes \(crashes)")
    XCTAssertEqual(crashes, [])
    XCTAssertGreaterThan(taps, 0)
  }

  /// Through the tour and setup: fill an empty field, then tap the button that moves on, until the tabs show.
  private func firstRun() -> Bool {
    for _ in 0..<30 {
      if !tabNames().isEmpty { return true }
      sleep(1)
      fillFields()
      let buttons = app.buttons.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
      if let next = buttons.last(where: { $0.label.contains(Self.onward) }) ?? buttons.last(where: { $0.identifier.hasSuffix("start") }) {
        next.tap()
      } else if let last = buttons.last {
        last.tap()
      }
    }
    return !tabNames().isEmpty
  }

  /// The kit tab bar's `tab.` buttons, or the system tab bar's.
  private func tabNames() -> [String] {
    let kit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tab.'")).allElementsBoundByIndex.map(\.identifier)
    return kit.isEmpty ? app.tabBars.buttons.allElementsBoundByIndex.map(\.label) : kit
  }

  private func tabButton(_ name: String) -> XCUIElement {
    name.hasPrefix("tab.") ? app.buttons[name] : app.tabBars.buttons[name]
  }

  /// Fresh launch, then tap the path. Returns the buttons a person can tap on the screen it ends on.
  private func open(_ path: [String]) -> [String] {
    app.terminate()
    app.launch()
    for (i, step) in path.enumerated() {
      let element = i == 0 ? tabButton(step) : button(step)
      guard element.waitForExistence(timeout: 8) else { return [] }
      if i == 0 { clearBlockers() }
      if !element.isHittable { app.swipeUp() }
      guard element.isHittable else { return [] }
      element.tap()
      sleep(1)
      if app.state == .notRunning { return [] }
      // An alert or a sheet from the system: leave it as it is; the next path starts fresh.
      if app.state != .runningForeground { return [] }
      fillFields()
    }
    let tabs = Set(tabNames())
    return app.buttons.allElementsBoundByIndex.compactMap { (b: XCUIElement) -> String? in
      guard b.exists, b.isHittable else { return nil }
      let name = b.identifier.isEmpty ? b.label : b.identifier
      guard !name.isEmpty, !tabs.contains(name), !b.label.contains(Self.risky), !name.contains(Self.risky) else { return nil }
      return name
    }.reduce(into: [String]()) { (names: inout [String], name: String) in if !names.contains(name) { names.append(name) } }
  }

  /// A sheet over the tabs (a sync clash after a reinstall): take its first way on, so the tabs can be reached.
  private func clearBlockers() {
    for _ in 0..<3 {
      let tabs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tab.'")).allElementsBoundByIndex
      guard !tabs.isEmpty, !tabs.contains(where: { $0.isHittable }) else { return }
      let buttons = app.buttons.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
      guard let next = buttons.first(where: { $0.label.contains(Self.onward) }) else { return }
      print("release crawl: cleared \(next.label)")
      next.tap()
      sleep(1)
    }
  }

  private func button(_ name: String) -> XCUIElement {
    let byId = app.buttons.matching(identifier: name).firstMatch
    return byId.exists ? byId : app.buttons[name].firstMatch
  }

  /// Text in every empty field on screen, then the keyboard away.
  private func fillFields() {
    for field in app.textFields.allElementsBoundByIndex where field.exists && field.isHittable {
      let value = field.value as? String ?? ""
      guard value.isEmpty || value == field.placeholderValue else { continue }
      field.tap()
      // A field that did not take focus (covered, or a picker) gets no text.
      // The keyboard may still be up for another field: type only when this one has the cursor.
      guard app.keyboards.firstMatch.waitForExistence(timeout: 2),
            (field.value(forKey: "hasKeyboardFocus") as? Bool) == true else { continue }
      field.typeText("Harbour 12")
    }
    if app.keyboards.firstMatch.exists {
      let done = app.keyboards.buttons.allElementsBoundByIndex.last { ["Return", "return", "Done", "done"].contains($0.label) }
      if let done { done.tap() } else { app.typeText("\n") }
    }
  }
}
