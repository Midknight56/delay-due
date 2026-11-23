import SwiftUI

/// Every icon name the views use (SF Symbols). A redesign swaps these here.
extension T {
  enum icon {
    static let chevronRight = "chevron.right"
    static let chevronLeft = "chevron.left"
    static let chevronDown = "chevron.down"
    static let checkboxOn = "checkmark.square.fill"
    static let checkboxOff = "square"
    static let radioOff = "circle"
    static let check = "checkmark"
    static let plus = "plus"
    static let minus = "minus"
    static let document = "doc.text"
    static let rulePack = "books.vertical"
    static let noText = "nosign"
    static let warning = "exclamationmark.triangle.fill"
    static let ready = "checkmark.circle.fill"
    static let notReady = "exclamationmark.circle"
    static let sync = "arrow.triangle.2.circlepath"
    static let offline = "wifi.slash"
    static let online = "wifi"
    static let device = "iphone"
    static let cloud = "cloud"
    static let lock = "lock"
    static let model = "cpu"
    static let ledger = "list.bullet.clipboard"
    static let account = "person.crop.circle"
    static let saveCopy = "externaldrive"
    static let openCopy = "tray.and.arrow.down"
    static let older = "clock.arrow.circlepath"
    static let about = "info.circle"
    static let privacy = "hand.raised"
    static let share = "square.and.arrow.up"
    static let flag = "flag.fill"
    static let checked = "checkmark.circle"
    static let addCircle = "plus.circle"
    static let lockFilled = "lock.fill"
    static let tabHome = "house"
    static let tabMore = "ellipsis.circle"
  }
}

#if DEBUG
/// Renders the bundled app icon.
@MainActor
enum Icon {
  static func render(to path: String) {
    // The icon always uses the default palette's light colours.
    let light = Theme.light
    let view = AppMark(size: 1024, background: light.background, line: light.main, ink: light.text, square: true)
    let r = ImageRenderer(content: view)
    r.scale = 1
    if let data = r.uiImage?.pngData() { try? data.write(to: URL(fileURLWithPath: path)) }
  }
}
#endif
