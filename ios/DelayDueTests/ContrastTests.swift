import Foundation
import HybridKit
import SwiftUI
import Testing
@testable import DelayDue

/// WCAG 1.4.3 on the theme roles, as Android `ThemeContrastTest.kt`: 4.5 to 1 for text, 3 to 1 for lines and the focus
/// ring. Every palette in the app's theme.json and the shell fallback, light and dark.
@MainActor
struct ContrastTests {
  static func pairs(_ s: [String: UInt32], mode: String) -> [Contrast.Pair] {
    var all: [Contrast.Pair] = []
    func add(_ text: String, _ back: String, _ ratio: Double = 4.5) {
      all.append(.init("\(text) on \(back) (\(mode))", text: s[text]!, background: s[back]!, large: ratio < 4.5))
    }
    for t in ["text", "second_text", "error"] { for b in ["background", "surface", "raised"] { add(t, b) } }
    add("second_on_raised", "raised")
    add("error_on_raised", "raised")
    add("main_text", "main")
    add("device_text", "device")
    add("cloud_text", "cloud")
    add("wait_text", "wait")
    add("background", "error")
    add("surface", "error")
    for t in ["line", "focus"] { for b in ["background", "surface", "raised"] { add(t, b, 3) } }
    return all
  }

  static func sets(_ shared: URL) throws -> [(String, [String: UInt32])] {
    let file = try Theme.file(shared: shared)
    return file.palettes.keys.sorted().flatMap { name in
      [("\(name) light", file.palettes[name]!.light)] + (file.palettes[name]!.dark.map { [("\(name) dark", $0)] } ?? [])
    }
  }

  @Test func everyPairPassesOnEveryPaletteAndMode() throws {
    let fallback = try #require(Bundle.main.url(forResource: "shell-theme", withExtension: "json"))
    let shellDir = FileManager.default.temporaryDirectory.appending(path: "contrast-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: shellDir.appending(path: "tables"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: shellDir) }
    try FileManager.default.copyItem(at: fallback, to: shellDir.appending(path: "tables/theme.json"))
    for (mode, set) in try Self.sets(Rig.sharedURL) + Self.sets(shellDir) {
      let faults = Contrast.faults(Self.pairs(set, mode: mode))
      #expect(faults == [], "\(faults)")
    }
  }

  /// Red test 2: a failing pair names itself and the ratio it needed.
  @Test func aFailingPairNamesThePairAndTheRatio() {
    var set = [String: UInt32]()
    for role in Theme.roles { set[role] = 0x000000 }
    set["text"] = 0x999999
    set["background"] = 0xFFFFFF
    let faults = Contrast.faults(Self.pairs(set, mode: "test"))
    let line = faults.first { $0.contains("text on background") && !$0.contains("second") }
    #expect(line?.contains("4.5") == true, "\(faults)")
  }
}
