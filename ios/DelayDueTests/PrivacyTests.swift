import Foundation
import Testing
@testable import DelayDue

@MainActor
struct PrivacyTests {
  @Test func thePrivacyAddressComesFromAppJson() throws {
    let shared = FileManager.default.temporaryDirectory.appending(path: Dates.newId())
    defer { try? FileManager.default.removeItem(at: shared) }
    let tables = shared.appending(path: "tables")
    try FileManager.default.createDirectory(at: tables, withIntermediateDirectories: true)
    let url = "https://example.com/privacy"
    let settings = ["app_id": AppInfo.shellId, "privacy_url": url]
    try JSONEncoder().encode(settings).write(to: tables.appending(path: "app.json"))
    #expect(AppInfo.privacyURL(shared: shared) == URL(string: url))
  }

  @Test func theMoreScreenHasThePrivacyRowOpeningThatAddress() throws {
    let url = StringsOnlyTests.sourceRoot.appending(path: "Screens/S19More.swift")
    let more = try String(contentsOf: url, encoding: .utf8)
    #expect(more.contains(#"S.t("more.privacy")"#))
    #expect(more.contains("AppInfo.privacyURL"))
    #expect(more.contains("openURL(url)"))
  }

  @Test func theLocalPrivacyWordsExplainSyncModelSendsAndDeletion() {
    let words = S.t("privacy.local")
    #expect(words.contains("sync") && words.contains("model") && words.contains("remove"))
  }

  /// The privacy page says events may carry a feature name of this app, and lists each "feature" value that way.
  @Test func thePrivacyPageSaysEventsMayNameAnAppFeature() throws {
    let root = StringsOnlyTests.sourceRoot.deletingLastPathComponent().deletingLastPathComponent()
    let page = try String(contentsOf: root.appending(path: "PRIVACY.md"), encoding: .utf8)
    #expect(page.contains("Events contain only fixed values, app feature names, or whole numbers"))
    let url = AppInfo.sharedURL.appending(path: "tables/events.json")
    let table = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let named = table.compactMap { name, spec in ((spec as? [String: Any])?["feature"] as? String) == "feature" ? name : nil }
    #expect(!named.isEmpty)
    for name in named.sorted() {
      let line = page.split(separator: "\n").first { $0.hasPrefix("- `\(name)` ") } ?? ""
      #expect(line.contains("feature (a feature name of this app)"), "\(name)")
    }
  }
}
