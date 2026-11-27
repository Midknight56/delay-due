import Foundation
import Testing
@testable import DelayDue

/// The shell reads its words from shared/tables/strings.en.json, the same file web and Android read; an app adds its own
/// strings.domain.en.json and iOS-only copy. Every key the code asks for must be in the joined tables.
@MainActor
struct ShellStringsTests {
  private func sharedTable() throws -> [String: String] {
    let url = AppInfo.sharedURL.appending(path: "tables/strings.en.json")
    return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
  }

  @Test func theAppCarriesNoWordsFileOfItsOwn() {
    #expect(Bundle.main.url(forResource: "shell-strings", withExtension: "json") == nil)
  }

  @Test func everySharedKeyReadsExactlyAsTheSharedTable() throws {
    let shared = try sharedTable()
    let differ = shared.keys.sorted().filter { S.table.table[$0] != shared[$0] }
    #expect(differ.isEmpty, "keys that differ from the shared table: \(differ)")
  }

  @Test func theChangedLinesFillTheirPlaceholders() {
    #expect(S.t("more.older_row", ["date": "Nov 2, 2026", "n": 1]) == "Nov 2, 2026, 1 record")
    #expect(S.t("restore.ready", ["date": "Nov 2, 2026", "n": 1]) == "A copy from Nov 2, 2026 with 1 record is ready.")
    #expect(S.t("up.sync_what") == "Workspace details and job status")
    #expect(S.t("chip.offline") == "Offline")
    #expect(S.t("setup.name_too_long") == "Use 60 characters or fewer.")
  }

  /// A copy of shared/ that names another app, the way an app repo's shared/ does.
  private func appShared() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "shared-\(UUID().uuidString)")
    try FileManager.default.copyItem(at: AppInfo.sharedURL, to: folder)
    let app = folder.appending(path: "tables/app.json")
    try? FileManager.default.removeItem(at: app)
    try Data(#"{"app_id": "com.example.otherapp", "app_name": "Other app"}"#.utf8).write(to: app)
    return folder
  }

  @Test func anAppReadsEverySharedKeyExactlyAsTheSharedTable() throws {
    let folder = try appShared()
    defer { try? FileManager.default.removeItem(at: folder) }
    let shared = try sharedTable()
    let words = try S.load(shared: folder).table
    let differ = shared.keys.sorted().filter { words[$0] != shared[$0] }
    #expect(differ.isEmpty, "keys that differ from the shared table: \(differ)")
  }

  enum JoinError: Error { case keyInBoth([String]) }

  /// The words an app reads: the shell table joined with the app's own strings.domain.en.json (absent in the kit).
  /// A key in both files is an error, the same rule the app's loader keeps.
  static func joinedTable(shared: URL) throws -> [String: String] {
    let tables = shared.appending(path: "tables")
    let shell = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: tables.appending(path: "strings.en.json")))
    let url = tables.appending(path: "strings.domain.en.json")
    guard FileManager.default.fileExists(atPath: url.path) else { return shell }
    let domain = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
    let both = Set(shell.keys).intersection(domain.keys).sorted()
    guard both.isEmpty else { throw JoinError.keyInBoth(both) }
    return shell.merging(domain) { shellWord, _ in shellWord }
  }

  /// Every S.t("key") literal in the app's Swift, in every folder (the shell's and the app's own Domain folder).
  static func keysAskedFor() throws -> [(file: String, key: String)] {
    let root = StringsOnlyTests.sourceRoot
    let files = (FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".swift") }.sorted()
    return try files.flatMap { file in
      keys(in: try String(contentsOf: root.appending(path: file), encoding: .utf8)).map { (file, $0) }
    }
  }

  /// The S.t("key") literals in one Swift text. A literal followed by + is only the start of a key built at run time.
  static func keys(in text: String) -> [String] {
    text.matches(of: /\bS\.t\("([\w.]+)"(?!\s*\+)/).map { String($0.1) }
  }

  @Test func aKeyBuiltAtRunTimeIsNotAKey() {
    let text = #"Text(S.t("s12.title")) Text(S.t("s12." + card.topic)) Text(S.t("s11.source_" +  kind))"#
    #expect(Self.keys(in: text) == ["s12.title"])
  }

  static func missing(from table: [String: String], in asked: [(file: String, key: String)]) -> [String] {
    asked.filter { table[$0.key] == nil }.map { "\($0.file): \($0.key)" }
  }

  @Test func everyKeyAskedForIsInTheJoinedTable() throws {
    let asked = try Self.keysAskedFor()
    #expect(!asked.isEmpty)
    let shared = try Self.joinedTable(shared: AppInfo.sharedURL)
    let url = try #require(Bundle.main.url(forResource: "strings.ios.en", withExtension: "json"))
    let local = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
    #expect(Set(shared.keys).isDisjoint(with: local.keys))
    let missing = Self.missing(from: shared.merging(local) { word, _ in word }, in: asked)
    #expect(missing.isEmpty, "keys in code that no table has: \(missing)")
  }

  /// An app's own key is found only in the joined table: checking the shell table alone calls it missing.
  @Test func anAppKeyIsFoundOnlyInTheJoinedTable() throws {
    let folder = try appShared()
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data(#"{"app.sample_key": "Sample"}"#.utf8).write(to: folder.appending(path: "tables/strings.domain.en.json"))
    let asked = [(file: "Sample.swift", key: "app.sample_key")]
    #expect(Self.missing(from: try sharedTable(), in: asked) == ["Sample.swift: app.sample_key"])
    #expect(Self.missing(from: try Self.joinedTable(shared: folder), in: asked).isEmpty)
    #expect(try S.load(shared: folder).table["app.sample_key"] == "Sample")
  }

  @Test func aKeyInBothTablesIsAnError() throws {
    let folder = try appShared()
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data(#"{"chip.offline": "Away"}"#.utf8).write(to: folder.appending(path: "tables/strings.domain.en.json"))
    #expect(throws: JoinError.self) { try Self.joinedTable(shared: folder) }
    #expect(throws: (any Error).self) { try S.load(shared: folder) }
  }

  @Test func anAppStopsAWorkspaceNameAtSixtyCharacters() throws {
    let folder = try appShared()
    defer { try? FileManager.default.removeItem(at: folder) }
    let schema = try #require(Schemas.load(shared: folder)["workspace.schema.json"]).schema
    #expect(schema["properties"]?["name"]?["maxLength"] == .number(60))
  }

  @Test func aWorkspaceNameStopsAtSixtyCharacters() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.startTestWorkspace(name: String(repeating: "a", count: 61)) == false)
    #expect(app.startTestWorkspace(name: String(repeating: "a", count: 60)))
  }
}
