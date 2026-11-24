import SwiftUI

/// Every icon the views use, by Material Symbols name (UI/Symbols.swift, made from symbols.txt). A name ending in
/// ".fill" draws the filled cut. A redesign swaps these here.
extension T {
  enum icon {
    static let chevronRight = "chevron_right"
    static let chevronLeft = "chevron_left"
    static let chevronDown = "expand_more"
    static let back = "arrow_back"
    static let checkboxOn = "check_box.fill"
    static let checkboxOff = "check_box_outline_blank"
    static let radioOff = "radio_button_unchecked"
    static let check = "check"
    static let plus = "add"
    static let minus = "remove"
    static let document = "description"
    static let noText = "block"
    static let warning = "warning.fill"
    static let ready = "check_circle.fill"
    static let notReady = "error"
    static let sync = "sync"
    static let synced = "cloud_done"
    static let waiting = "hourglass_empty"
    static let offline = "wifi_off"
    static let online = "wifi"
    static let device = "smartphone"
    static let cloud = "cloud"
    static let lock = "lock"
    static let model = "memory"
    static let ledger = "list_alt"
    static let account = "account_circle"
    static let saveCopy = "save"
    static let openCopy = "download"
    static let older = "history"
    static let about = "info"
    static let privacy = "back_hand"
    static let share = "ios_share"
    static let flag = "flag.fill"
    static let checked = "check_circle"
    static let addCircle = "add_circle"
    static let lockFilled = "lock.fill"
    static let rulePack = "library_books"
    static let close = "close"
    static let stepWaiting = "priority_high"
    static let secondReaderOff = "cloud_off"
    static let write = "edit_note"
    static let edit = "edit"
    static let copy = "content_copy"
    static let pdf = "picture_as_pdf"
    static let sentOn = "event"
    static let tabHome = "airplane_ticket"
    static let tabMore = "more_horiz"
  }

  /// Icon size: 22 at normal text and 33 at 200% (11 + 11 times the text size). Chips use 80% of it.
  enum iconSize {
    static let base: CGFloat = 11
    static let chip: CGFloat = 0.8
    /// The big picture on a tour card.
    static let tour: CGFloat = 2.5
    /// The icon inside a case step mark.
    static let mark: CGFloat = 0.7
  }
}

/// A Material Symbols icon from the app's bundled subset font. It grows with the text size and is hidden from
/// VoiceOver (the words next to it carry the meaning).
struct SymbolIcon: View {
  var name: String
  /// The filled cut (the active tab), on top of a name's own ".fill".
  var filled = false
  /// A share of the icon size: 1 for a row or tab, `T.iconSize.chip` in a chip; a larger share for a hero picture.
  var scale: CGFloat = 1
  @ScaledMetric(relativeTo: .body) private var grow: CGFloat = T.iconSize.base

  init(_ name: String, filled: Bool = false, scale: CGFloat = 1) {
    self.name = name
    self.filled = filled
    self.scale = scale
  }

  var body: some View {
    let fill = filled || name.hasSuffix(".fill")
    let key = fill && name.hasSuffix(".fill") ? String(name.dropLast(5)) : name
    let code = Sym.codes[key]
    #if DEBUG
    let _ = code == nil ? assertionFailure("icon \(key) is not in symbols.txt") : ()
    #endif
    Text(code ?? "")
      .font(.custom(fill ? Sym.filledFont : Sym.plainFont, fixedSize: (T.iconSize.base + grow) * scale))
      .accessibilityHidden(true)
  }
}

#if DEBUG
/// Renders the bundled app icon: the app's AppMark image (its icon SVG) when it has one, else the kit grid.
@MainActor
enum Icon {
  static func render(to path: String) {
    // The icon always uses the default palette's light colours.
    let light = Theme.light
    let view = Group {
      if let image = UIImage(named: "AppMark") {
        Image(uiImage: image).resizable().interpolation(.high).frame(width: 1024, height: 1024)
      } else {
        AppMark(size: 1024, background: light.background, line: light.main, ink: light.text, square: true)
      }
    }
    let r = ImageRenderer(content: view)
    r.scale = 1
    r.isOpaque = true
    if let data = r.uiImage?.pngData() { try? data.write(to: URL(fileURLWithPath: path)) }
  }
}
#endif
