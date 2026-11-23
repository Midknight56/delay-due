import Foundation
import SwiftUI
import Testing
@testable import DelayDue

/// APP-THEME on iOS: the colours come from `shared/tables/theme.json`, as on web and Android.
@MainActor
struct ThemeTests {
  static func hex(_ c: Color, dark: Bool = false) -> UInt32 {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(c).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
    return (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8) | UInt32((b * 255).rounded())
  }

  static let copperLight = ##"{"background":"#F7F5F0","surface":"#FFFFFF","raised":"#E8E6E0","text":"#1E2422","second_text":"#414743","second_on_raised":"#414743","line":"#202722","main":"#C0622B","main_text":"#000000","device":"#1C8C5E","device_text":"#000000","cloud":"#DAE8EF","cloud_text":"#1E2422","wait":"#FAE6B9","wait_text":"#1E2422","error":"#792921","error_on_raised":"#792921","accent":"#C0622B","focus":"#33352B","shade":"#000000"}"##

  /// A copy of the shell's shared folder with its own theme.json (nil removes the file).
  static func shared(theme: String?) throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appending(path: "theme-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir.appending(path: "tables"), withIntermediateDirectories: true)
    if let theme { try Data(theme.utf8).write(to: dir.appending(path: "tables/theme.json")) }
    return dir
  }

  @Test func anAppThemeFileGivesItsDefaultPalette() throws {
    let dir = try Self.shared(theme: ##"{"default":"Copper wire","palettes":{"Copper wire":{"light":\##(Self.copperLight)}}}"##)
    defer { try? FileManager.default.removeItem(at: dir) }
    let p = try Theme.load(shared: dir).palette
    #expect(Self.hex(p.background) == 0xF7F5F0)
    #expect(Self.hex(p.text) == 0x1E2422)
    #expect(Self.hex(p.main) == 0xC0622B)
    #expect(Self.hex(p.deviceChip) == 0x1C8C5E)
    #expect(!p.hasDark)
    #expect(Self.hex(p.background, dark: true) == 0xF7F5F0, "no dark set: the app stays light")
  }

  @Test func noAppFileFallsBackToTheShellPalette() throws {
    let dir = try Self.shared(theme: nil)
    defer { try? FileManager.default.removeItem(at: dir) }
    let loaded = try Theme.load(shared: dir)
    #expect(loaded.name == "Shell")
    #expect(Self.hex(loaded.palette.background) == 0xF6F4EF)
  }

  @Test func theBundledFallbackIsTheShellsOwnFile() throws {
    let bundled = try #require(Bundle.main.url(forResource: "shell-theme", withExtension: "json"))
    let shellFile = Rig.sharedURL.appending(path: "tables/theme.json")
    if (try? Theme.load(shared: Rig.sharedURL).name) == "Shell" {
      #expect(try Data(contentsOf: bundled) == Data(contentsOf: shellFile))
    }
  }

  @Test func theDarkSetIsUsedInDarkMode() throws {
    let darkSet = Self.copperLight.replacingOccurrences(of: "#F7F5F0", with: "#101210").replacingOccurrences(of: "#1E2422", with: "#F0F0F0")
    let dir = try Self.shared(theme: ##"{"default":"Copper wire","palettes":{"Copper wire":{"light":\##(Self.copperLight),"dark":\##(darkSet)}}}"##)
    defer { try? FileManager.default.removeItem(at: dir) }
    let p = try Theme.load(shared: dir).palette
    #expect(p.hasDark)
    #expect(Self.hex(p.background) == 0xF7F5F0)
    #expect(Self.hex(p.background, dark: true) == 0x101210)
    #expect(Self.hex(p.text, dark: true) == 0xF0F0F0)
  }

  @Test func aMissingRoleIsAnErrorThatNamesIt() throws {
    let dir = try Self.shared(theme: ##"{"default":"A","palettes":{"A":{"light":{"background":"#FFFFFF"}}}}"##)
    defer { try? FileManager.default.removeItem(at: dir) }
    #expect { _ = try Theme.load(shared: dir) } throws: { "\($0.localizedDescription)".contains("surface") }
  }

  /// Red test 3: no colour value in a shell Swift file outside the theme loader.
  @Test func noColourLiteralOutsideTheThemeLoader() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "DelayDue")
    let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }
      .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "Theme.swift" }
    let bad = /Color\(red:|Color\(hex|UIColor\(red:|0x[0-9A-Fa-f]{6}\b|"#[0-9A-Fa-f]{6}"/
    var found: [String] = []
    for f in files {
      for (n, line) in try String(contentsOf: f, encoding: .utf8).components(separatedBy: "\n").enumerated() where line.contains(bad) {
        found.append("\(f.lastPathComponent):\(n + 1)")
      }
    }
    #expect(found.isEmpty, "\(found)")
    let theme = try String(contentsOf: root.appending(path: "UI/Theme.swift"), encoding: .utf8)
    #expect(!theme.contains(/0x[0-9A-Fa-f]{6}\b/), "the loader holds no palette values")
  }

  @Test func theWordsComeFromTheSharedFile() {
    #expect(S.t("common.cancel") == "Cancel")
    #expect(S.t("common.bytes", ["n": 2]) == "2 bytes")
    #expect(S.t("tab.home") == "Home")
    #expect(S.t("not.a.key") == "not.a.key")
  }
}
