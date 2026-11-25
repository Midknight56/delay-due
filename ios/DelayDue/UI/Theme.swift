import CoreText
import HybridKit
import SwiftUI
import UIKit

/// The colours, by the theme roles every platform shares, read from `shared/tables/theme.json` (the default palette,
/// its light set and an optional dark set). Each colour follows the phone's light or dark setting; with no dark set the
/// light colour is used in both. No view holds a colour value.
struct Palette {
  var hasDark: Bool
  var background: Color
  var surface: Color
  var raised: Color
  var text: Color
  var secondText: Color
  var secondOnRaised: Color
  var line: Color
  var main: Color
  var mainText: Color
  var deviceChip: Color
  var deviceChipText: Color
  var cloudChip: Color
  var cloudChipText: Color
  var waiting: Color
  var waitingText: Color
  var error: Color
  var errorOnRaised: Color
  var accent: Color
  var focus: Color
  var shade: Color
  /// The 1 point line between rows in a list card and above the tab bar. Optional in theme.json: the line colour
  /// when a palette has none.
  var hair: Color
  /// Done marks and saved. Optional: text when a palette has none.
  var ok: Color
  /// The amount and orange words. Optional: text when a palette has none.
  var accentText: Color

  /// One colour that follows light and dark. SwiftUI resolves it on its render thread too, so the closure belongs to no
  /// actor and only picks between two colours made here (a main actor closure stopped the app there).
  nonisolated static func dynamic(day: UIColor, night: UIColor) -> UIColor {
    UIColor { @Sendable trait in trait.userInterfaceStyle == .dark ? night : day }
  }

  init(light: [String: UInt32], dark: [String: UInt32]?) {
    func c(_ role: String, or fallback: String? = nil) -> Color {
      let key = light[role] == nil ? fallback ?? role : role
      let day = Theme.uiColor(light[key] ?? 0)
      guard let night = (dark?[role] ?? dark?[key]).map(Theme.uiColor) else { return Color(uiColor: day) }
      return Color(uiColor: Palette.dynamic(day: day, night: night))
    }
    hasDark = dark != nil
    background = c("background"); surface = c("surface"); raised = c("raised")
    text = c("text"); secondText = c("second_text"); secondOnRaised = c("second_on_raised"); line = c("line")
    main = c("main"); mainText = c("main_text")
    deviceChip = c("device"); deviceChipText = c("device_text")
    cloudChip = c("cloud"); cloudChipText = c("cloud_text")
    waiting = c("wait"); waitingText = c("wait_text")
    error = c("error"); errorOnRaised = c("error_on_raised")
    accent = c("accent"); focus = c("focus"); shade = c("shade")
    hair = c("hair", or: "line")
    ok = c("ok", or: "text"); accentText = c("accent_text", or: "text")
  }
}

/// The theme file: `{"default": name, "palettes": {name: {"light": {...}, "dark": {...}}}}`. With no app file the
/// shell's own palette, bundled as `shell-theme.json`, is used.
enum Theme {
  static let roles = ["background", "surface", "raised", "text", "second_text", "second_on_raised", "line", "main",
                      "main_text", "device", "device_text", "cloud", "cloud_text", "wait", "wait_text", "error",
                      "error_on_raised", "accent", "focus", "shade"]
  /// Roles a palette may leave out; each view names its fallback.
  static let optionalRoles = ["hair", "ok", "accent_text"]

  struct Sets { var light: [String: UInt32]; var dark: [String: UInt32]? }
  struct File { var name: String; var palettes: [String: Sets] }

  static let loaded = DomainFiles.loadForLaunch { try load(shared: AppInfo.sharedURL) }
  /// The default palette's light set alone (the app icon).
  static var light: Palette {
    let f = DomainFiles.loadForLaunch { try file(shared: AppInfo.sharedURL) }
    return Palette(light: f.palettes[f.name]!.light, dark: nil)
  }

  static func load(shared: URL) throws -> (name: String, palette: Palette) {
    let f = try file(shared: shared)
    let sets = f.palettes[f.name]!
    return (f.name, Palette(light: sets.light, dark: sets.dark))
  }

  static func file(shared: URL) throws -> File {
    let url = shared.appending(path: "tables/theme.json")
    let fallback = Bundle.main.url(forResource: "shell-theme", withExtension: "json")
    guard let json = try DomainFiles.read(url, decode: JSONValue.init(data:))
            ?? fallback.flatMap({ try DomainFiles.read($0, decode: JSONValue.init(data:)) }) else {
      throw DomainFiles.LoadError.invalid(file: "theme.json", reason: "missing")  // words-ok: a launch error for logs
    }
    func fail(_ why: String) -> Error { DomainFiles.LoadError.invalid(file: "theme.json", reason: why) }
    guard let name = json["default"]?.stringValue, let all = json["palettes"]?.objectValue, all[name] != nil else {
      throw fail("default names no palette")  // words-ok: a launch error for logs
    }
    var palettes: [String: Sets] = [:]
    for (key, value) in all {
      guard let light = value["light"] else { throw fail("\(key): no light set") }  // words-ok: a launch error for logs
      palettes[key] = Sets(light: try set(light, "\(key).light", fail), dark: try value["dark"].map { try set($0, "\(key).dark", fail) })
    }
    return File(name: name, palettes: palettes)
  }

  private static func set(_ value: JSONValue, _ where_: String, _ fail: (String) -> Error) throws -> [String: UInt32] {
    var out: [String: UInt32] = [:]
    for role in roles {
      guard let text = value[role]?.stringValue, text.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil,
            let n = UInt32(text.dropFirst(), radix: 16) else { throw fail("\(where_).\(role)") }
      out[role] = n
    }
    for role in optionalRoles {
      guard let raw = value[role] else { continue }
      guard let text = raw.stringValue, text.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil,
            let n = UInt32(text.dropFirst(), radix: 16) else { throw fail("\(where_).\(role)") }
      out[role] = n
    }
    return out
  }

  static func uiColor(_ hex: UInt32) -> UIColor {
    UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
  }
}

/// Type, shape and spacing. Overpass for words, Overpass Mono for flights, amounts, byte counts and dates.
enum T {
  static var p: Palette { Theme.loaded.palette }

  static let edge: CGFloat = 16
  static let gap: CGFloat = 12
  static let pad: CGFloat = 8
  static let buttonHeight: CGFloat = 52
  static let corner: CGFloat = 16
  /// The visible chip pill; the tap area around it is 44 high.
  static let chipHeight: CGFloat = 28

  static let words = "Overpass"  // words-ok: font name
  static let mono = "Overpass Mono"  // words-ok: font name

  /// Called once at launch: the bundled fonts (words, numbers and the two icon cuts) are registered for this process.
  static func registerFonts() {
    for name in ["Overpass", "OverpassMono", "AppSymbols", "AppSymbolsFill"] {
      if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
    }
  }

  static func font(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
    .custom(words, size: size, relativeTo: style).weight(weight)
  }

  static func money(_ size: CGFloat = 17, _ weight: Font.Weight = .medium, relativeTo style: Font.TextStyle = .body) -> Font {
    .custom(mono, size: size, relativeTo: style).weight(weight)
  }

  /// Hero number 40 bold, screen title 30 heavy, body 17, small 14 (nothing smaller), button 17 bold, tab 13.
  static let hero = font(40, .bold, relativeTo: .largeTitle)
  /// The amount on the verdict pass: 60 mono bold, capped to the screen width by the view.
  static let amount = money(60, .bold, relativeTo: .largeTitle)
  /// Flight numbers and the late time: 26 mono bold.
  static let flight = money(26, .bold, relativeTo: .title)
  static let title = font(30, .heavy, relativeTo: .largeTitle)
  static let body = font(17)
  static let bodyBold = font(17, .semibold)
  static let small = font(14, .regular, relativeTo: .footnote)
  static let smallBold = font(14, .semibold, relativeTo: .footnote)
  static let button = font(17, .bold)
  /// The words in a chip and the app name in the header.
  static let chip = font(14, .bold, relativeTo: .footnote)
  static let label = font(14, .semibold, relativeTo: .footnote)
  /// A list row name.
  static let row = font(18, .bold)
  /// A tab label; the active tab is heavier.
  static func tab(selected: Bool) -> Font { font(13, selected ? .heavy : .semibold, relativeTo: .caption) }
}

extension T {
  enum space {
    static let none: CGFloat = 0
    /// A title over its detail line.
    static let hair: CGFloat = 2
    static let tight: CGFloat = 4
    /// A label over its field, a stack of small rows.
    static let snug: CGFloat = 6
    static let cozy: CGFloat = 8
    /// Side padding of a dropdown button.
    static let menu: CGFloat = 10
    /// Side padding of a chip: 7 before the icon, 10 after the words.
    static let chipLead: CGFloat = 7
    static let chip: CGFloat = 10
    /// Between a chip's icon and its words.
    static let chipGap: CGFloat = 5
    /// Side padding of a choice pill.
    static let choice: CGFloat = 14
    /// Extra padding inside the hero card.
    static let hero: CGFloat = 16
  }

  /// Corner radii.
  enum radius {
    static let card: CGFloat = T.corner
    static let field: CGFloat = 10
    static let control: CGFloat = 8
    static let tile: CGFloat = 6
    static let accent: CGFloat = 2
    /// The active tab's fill.
    static let tab: CGFloat = 10
    /// Buttons and fields.
    static let button: CGFloat = 10
    /// Chips keep the board's 14.
    static let chip: CGFloat = 14
  }

  /// Line widths.
  enum stroke {
    static let hairline: CGFloat = 1
    static let edge: CGFloat = 2
    static let dash: [CGFloat] = [5, 4]
    /// The edge of a pass.
    static let pass: CGFloat = 1.5
  }

  /// Fixed frame sizes of controls and rows.
  enum size {
    static let touch: CGFloat = 44
    static let field: CGFloat = 48
    static let titleRow: CGFloat = 52
    static let toggleRow: CGFloat = 52
    static let listRow: CGFloat = 56
    /// A row in a list card: 52 with one line, 64 with a value under the name.
    static let cardRow: CGFloat = 52
    static let cardRowTall: CGFloat = 64
    /// Each tab is at least this high, and its column at least `tabColumn` wide (both grow with the text size).
    static let tab: CGFloat = 52
    static let tabColumn: CGFloat = 60
    /// The notch at each end of a tear line.
    static let notch: CGFloat = 14
    /// A mark on the case line.
    static let mark: CGFloat = 24
    static let itemRow: CGFloat = 60
    static let pickTile: CGFloat = 52
    static let photoTile: CGFloat = 64
    static let iconColumn: CGFloat = 28
    static let toggleWidth: CGFloat = 52
    static let toggleHeight: CGFloat = 32
    static let toggleKnob: CGFloat = 24
    static let toggleLabel: CGFloat = 28
    static let qtyLabel: CGFloat = 36
    static let setButton: CGFloat = 90
    static let editorMin: CGFloat = 200
    static let photoPreview: CGFloat = 200
    static let emptyPicture: CGFloat = 120
    static let tourPicture: CGFloat = 140
    static let heroMin: CGFloat = 150
    static let waveHeight: CGFloat = 8
    static let accentBar: CGFloat = 4
    static let hairline: CGFloat = 1
    /// The app mark in the top bar, and the wave line under it.
    static let markBar: CGFloat = 26
    static let waveReading: CGFloat = 48
    static let tourDot: CGFloat = 10
    static let tourDotCurrent: CGFloat = 24
    static let heroWaveExtra: CGFloat = 6
    /// The bottom bar of a task screen: 12 above and below its buttons (the home bar space is added to it).
    static let pinnedPad: CGFloat = 12
  }

  /// How long a field a greyed button points to keeps its outline, in seconds.
  static let pointSeconds: Double = 6
  /// The smallest a row's words may shrink to so that no word breaks over two lines.
  static let wholeWordScale: CGFloat = 0.6

  /// Opacity of pressed, off and soft states.
  enum fade {
    static let pressed: Double = 0.85
    static let off: Double = 0.45
    static let dangerEdge: Double = 0.7
  }


  // Money, byte counts and dates, by role.
  static let moneyFine = money(12)
  static let moneyNote = money(13)
  static let moneySmall = money(14)
  static let moneyRow = money(15)
  static let moneyBody = money(17, .semibold)
  static let moneyTotal = money(20, .semibold)
}
