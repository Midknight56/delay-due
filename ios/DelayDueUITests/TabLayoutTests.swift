import UIKit
import XCTest

@MainActor
final class TabLayoutTests: XCTestCase {
  func testTabsAndLastFormControlFitAt320PointsWithTheLargestText() throws {
    let app = launch(size: "UICTContentSizeCategoryAccessibilityXXXL", width: 320)
    let window = app.windows.firstMatch
    let viewport = app.descendants(matching: .any)["test.tabs.viewport"]
    XCTAssertTrue(viewport.waitForExistence(timeout: 5))
    XCTAssertEqual(viewport.frame.width, 320, accuracy: 1)
    let tabs = try assertTabs(app, inside: viewport.frame.intersection(window.frame), minimumLabelHeight: 30)

    assertNavigation(app, tabs: tabs)
    assertWholeTitle(app, inside: viewport.frame.intersection(window.frame))
    shot("tabs-320-xxxl-more")
    assertModelList(app, inside: viewport.frame.intersection(window.frame))
    shot("tabs-320-xxxl-models")
    app.scrollViews["more.scroll"].swipeUp()
    shot("tabs-320-xxxl-switch")

    tabs.home.tap()
    let scroll = app.scrollViews["test.tabs.form"]
    let name = app.textFields["test.tabs.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
    XCTAssertLessThanOrEqual(tabs.home.frame.maxY, keyboard.frame.minY + 1)

    let last = app.buttons["test.tabs.last"]
    scrollTo(last, in: scroll)
    assertAboveTabs(last, tabs: tabs)
    shot("tabs-320-xxxl-keyboard")
    last.tap()
    XCTAssertEqual(last.value as? String, "On")
    XCTAssertTrue(keyboard.exists)

    let done = keyboard.buttons.matching(NSPredicate(format: "label ==[c] %@", "Done")).firstMatch
    XCTAssertTrue(done.exists)
    done.tap()
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    scrollTo(last, in: scroll)
    assertAboveTabs(last, tabs: tabs)
    last.tap()
    XCTAssertEqual(last.value as? String, "Off")
  }

  func testTheMoreTitleKeepsTwelvePointsBelowTheStatusChips() {
    let layouts: [(String, Int?)] = [
      ("UICTContentSizeCategoryAccessibilityXXXL", 320),
      (UIContentSizeCategory.large.rawValue, nil)
    ]
    for (size, width) in layouts {
      let app = launch(size: size, width: width)
      let title = app.staticTexts["more.title"]
      XCTAssertTrue(title.waitForExistence(timeout: 5), size)
      let signal = app.descendants(matching: .any)["bar.signal"]
      let sync = app.buttons["bar.sync"]
      XCTAssertTrue(signal.exists && sync.exists, size)
      let chipsBottom = max(signal.frame.maxY, sync.frame.maxY)
      XCTAssertGreaterThanOrEqual(title.frame.minY - chipsBottom, 12, size)
    }
  }

  /// At 320 points with the largest text the More rows broke their titles ("Ledge r"): every word in a row reads whole.
  func testMoreRowTitlesStayWholeAt320PointsWithTheLargestText() throws {
    let app = launch(size: "UICTContentSizeCategoryAccessibilityXXXL", width: 320)
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    let scroll = app.scrollViews["more.scroll"]
    let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "more.link."))
    XCTAssertGreaterThan(rows.count, 0)
    for id in rows.allElementsBoundByIndex.map(\.identifier) {
      let row = app.buttons[id]
      // A row can be taller than the space between the header and the tabs: read its top, then drag and read its
      // bottom, each time only where it shows.
      let shown = scroll.frame.intersection(app.buttons["tab.home"].exists
        ? CGRect(x: 0, y: 0, width: app.frame.width, height: app.buttons["tab.home"].frame.minY) : app.frame)
      for _ in 0..<12 where row.frame.minY < shown.minY || row.frame.minY > shown.midY { drag(scroll, up: row.frame.minY > shown.midY) }
      var lines = try readLines(row, in: app, within: shown)
      shot("more-320-xxxl-\(id)")
      for _ in 0..<6 where row.frame.maxY > shown.maxY { drag(scroll, up: true, by: 0.2) }
      lines += try readLines(row, in: app, within: shown)
      let words = Set(lines.flatMap { $0.split(separator: " ").map(String.init) })
      for word in row.label.replacingOccurrences(of: ",", with: "").split(separator: " ").map(String.init) {
        XCTAssertTrue(words.contains(word), "\(id): \(word) is not whole in \(words)")
      }
    }
  }

  func testTabsFitAtDefaultTextSizeOnAWiderPhone() throws {
    let app = launch(size: "UICTContentSizeCategoryL")
    let window = app.windows.firstMatch
    XCTAssertTrue(window.waitForExistence(timeout: 5))
    try XCTSkipUnless(window.frame.width > 320, "Run on a phone wider than 320 points")
    let tabs = try assertTabs(app, inside: window.frame)
    assertNavigation(app, tabs: tabs)
  }

  /// The workspace name in the top bar wraps instead of ending in an ellipsis: the app reports the height the whole
  /// name needs at the bar's width and the height it got.
  private func assertWholeTitle(_ app: XCUIApplication, inside bounds: CGRect) {
    let title = app.descendants(matching: .any)["bar.title"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(title.frame), "the title stays inside the screen")
    let parts = ((title.value as? String) ?? "").split(separator: " ").compactMap { Double($0) }
    XCTAssertEqual(parts.count, 2, "needed and shown heights")
    if parts.count == 2 { XCTAssertEqual(parts[1], parts[0], accuracy: 1, "the title is cut") }
  }

  private func shot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func launch(size: String, width: Int? = nil) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-offline", "-fakeModel", "-uiTest", "tabLayout",
                           "-screen", "S19", "-AppleLanguages", "(en)",
                           "-UIPreferredContentSizeCategoryName", size]
    if let width { app.launchArguments += ["-width", String(width)] }
    app.launch()
    return app
  }

  private func assertTabs(_ app: XCUIApplication, inside bounds: CGRect, minimumLabelHeight: CGFloat = 1) throws
    -> (home: XCUIElement, more: XCUIElement) {
    let ordered = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["tab.home", "tab.more"]))
    XCTAssertEqual(ordered.allElementsBoundByIndex.map(\.identifier), ["tab.home", "tab.more"])
    let tabs = (home: ordered["tab.home"], more: ordered["tab.more"])
    for (button, word) in [(tabs.home, "Home"), (tabs.more, "More")] {
      XCTAssertEqual(button.label, word)
      let frame = button.frame
      XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(frame))
      XCTAssertGreaterThanOrEqual(frame.height, 44)
      XCTAssertGreaterThanOrEqual(frame.width, 44)

      // The app reports the label frame in the button's coordinates and the size of the full word.
      let value = try XCTUnwrap(button.value as? String)
      let parts = value.split(separator: " ").compactMap { Double($0) }
      XCTAssertEqual(parts.count, 6)
      let label = CGRect(x: frame.minX + parts[0], y: frame.minY + parts[1], width: parts[2], height: parts[3])
      XCTAssertGreaterThanOrEqual(label.height, minimumLabelHeight)
      XCTAssertEqual(label.width, parts[4], accuracy: 1)
      XCTAssertEqual(label.height, parts[5], accuracy: 1)
      XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(label))
    }
    return tabs
  }

  private func assertNavigation(_ app: XCUIApplication, tabs: (home: XCUIElement, more: XCUIElement)) {
    let moreTitle = app.staticTexts["more.title"]
    XCTAssertTrue(moreTitle.waitForExistence(timeout: 5))
    XCTAssertTrue(tabs.more.isSelected)
    XCTAssertFalse(tabs.home.isSelected)

    tabs.home.tap()
    XCTAssertTrue(app.staticTexts["Cases"].waitForExistence(timeout: 5))
    XCTAssertTrue(tabs.home.isSelected)
    XCTAssertFalse(tabs.more.isSelected)

    tabs.more.tap()
    XCTAssertTrue(moreTitle.waitForExistence(timeout: 5))
    XCTAssertTrue(tabs.more.isSelected)
    XCTAssertFalse(tabs.home.isSelected)
    XCTAssertFalse(app.staticTexts["Cases"].exists)
  }

  private func assertModelList(_ app: XCUIApplication, inside bounds: CGRect) {
    let list = app.staticTexts["more.models"]
    scrollTo(list, in: app.scrollViews["more.scroll"])
    XCTAssertTrue(list.label.hasPrefix("Models: "))
    XCTAssertGreaterThan(list.label.count, "Models: ".count)
    XCTAssertGreaterThan(list.frame.width, 0)
    XCTAssertLessThanOrEqual(list.frame.width, bounds.width)
    XCTAssertGreaterThanOrEqual(list.frame.minX, bounds.minX - 1)
    XCTAssertLessThanOrEqual(list.frame.maxX, bounds.maxX + 1)
  }

  /// One short drag on the scroll: up moves the content up.
  private func drag(_ scroll: XCUIElement, up: Bool, by share: CGFloat = 0.3) {
    let from = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: up ? 0.6 : 0.3))
    from.press(forDuration: 0.05, thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: up ? 0.6 - share : 0.3 + share)))
  }

  private func scrollTo(_ element: XCUIElement, in scroll: XCUIElement) {
    XCTAssertTrue(scroll.exists)
    for _ in 0..<20 {
      let bounds = scroll.frame
      let frame = element.exists ? element.frame : .zero
      if !frame.isEmpty, element.isHittable, bounds.insetBy(dx: -1, dy: -1).contains(frame) { return }
      let back = !frame.isEmpty && frame.minY < bounds.minY && frame.height < bounds.height
      let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: back ? 0.25 : 0.75))
      let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: back ? 0.75 : 0.25))
      start.press(forDuration: 0.05, thenDragTo: end)
    }
    XCTAssertTrue(element.isHittable)
  }

  private func assertAboveTabs(_ last: XCUIElement, tabs: (home: XCUIElement, more: XCUIElement)) {
    XCTAssertTrue(last.isHittable)
    XCTAssertLessThanOrEqual(last.frame.maxY, min(tabs.home.frame.minY, tabs.more.frame.minY))
  }
}
