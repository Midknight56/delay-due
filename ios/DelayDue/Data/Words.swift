import DelayLogic
import Foundation

nonisolated enum S {
  static let table = DomainFiles.loadForLaunch { try load(shared: AppInfo.sharedURL) }

  static func load(shared: URL) throws -> WordTable {
    let tables = shared.appending(path: "tables")
    let common = WordTable(url: tables.appending(path: "strings.en.json")).table
    // shared/tables/strings.en.json is the one source of shell words, the same file web and Android read.
    let app = AppInfo.read(shared: shared)
    let base = common
    let appWords = WordTable(url: tables.appending(path: "app.json")).table.filter { $0.key.contains(".") }
    let inline = appWords.merging(app.strings ?? [:]) { _, nested in nested }
    let useInline = AppInfo.isShell(shared: app) || app.appId == nil
    let shell = base.merging(useInline ? inline : [:]) { _, app in app }
    let url = tables.appending(path: "strings.domain.en.json")
    let domain = try DomainFiles.read(url) { try JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
    let words = try DomainFiles.merge(shell, domain, from: url)
    let phone = Bundle.main.url(forResource: "strings.ios.en", withExtension: "json")
      .map { WordTable(url: $0).table } ?? [:]
    let local = phone.merging(["letter.short_subject": builtInLetter.subject, "letter.short_body": builtInLetter.body]) {
      _, builtIn in builtIn
    }
    return WordTable(table: words.merging(local) { shared, _ in shared })
  }

  /// The setup name hint: the app's own workspace_name_hint when its domain words give one, else setup.name_hint.
  static var nameHint: String { nameHint(in: table) }

  static func nameHint(in words: WordTable) -> String {
    words.table["workspace_name_hint"] ?? words.text("setup.name_hint")
  }

  static func t(_ key: String, _ vars: [String: Any] = [:]) -> String {
    table.text(key, vars.mapValues { "\($0)" })
  }

  @MainActor static func featureName(_ id: String) -> String {
    if id == AIService.probe { return t("ledger.probe") }
    return table.table["up.feature_\(id)"] ?? t("ledger.task")
  }

  static var shortLetter: LetterDraft {
    LetterDraft(subject: t("letter.short_subject"), body: t("letter.short_body"))
  }
}

/// The first run tour's words: the app's own `app.tour.N.title` and `app.tour.N.line` from its domain strings, else the
/// shell's line, card by card. On card 2 `app.tour.2.line` stands for both model lines, and `app.tour.2.line_model` or
/// `app.tour.2.line_none` win when given (web `S01Tour.tsx`, Android the tour screen).
nonisolated enum Tour {
  static func title(_ n: Int, in words: WordTable = S.table) -> String {
    words.table["app.tour.\(n).title"] ?? words.text("tour.\(n).title")
  }

  static func line(_ n: Int, model: Bool, in words: WordTable = S.table) -> String {
    guard n == 2 else { return words.table["app.tour.\(n).line"] ?? words.text("tour.\(n).line") }
    let which = model ? "line_model" : "line_none"
    return words.table["app.tour.2.\(which)"] ?? words.table["app.tour.2.line"] ?? words.text("tour.2.\(which)")
  }
}

nonisolated enum AppInfo {
  static let sharedURL = Bundle.main.url(forResource: "shared", withExtension: nil) ?? Bundle.main.bundleURL.appending(path: "shared")
  private static let values = read(shared: sharedURL)
  private static let useShared = isShell(shared: values)

  struct Settings: Decodable, Sendable {
    var appId: String?
    var name: String?
    var shortName: String?
    var version: String?
    var privacyURL: String?
    var strings: [String: String]?

    enum CodingKeys: String, CodingKey {
      case appId = "app_id"
      case name = "app_name"
      case shortName = "short_name"
      case version, strings
      case privacyURL = "privacy_url"
    }
  }

  static func read(shared: URL) -> Settings {
    let url = shared.appending(path: "tables/app.json")
    let data = try? Data(contentsOf: url)
    return data.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
  }

  static func isShell(shared: URL) -> Bool { isShell(shared: read(shared: shared)) }

  /// Built from parts so the app rename step (scaffold_app and carry sed) leaves it alone.
  static let shellId = ["com", "midknightltd", "hybrid" + "shell"].joined(separator: ".")

  static func isShell(shared: Settings) -> Bool {
    shared.appId == shellId
  }

  static var name: String { (useShared ? values.name : nil) ?? S.t("app.name") }
  static var shortName: String { (useShared ? values.shortName : nil) ?? name }
  static var version: String { (useShared ? values.version : nil) ?? Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1" }
  static var privacyURL: URL? {
    privacyURL(shared: sharedURL)
  }

  static func privacyURL(shared: URL) -> URL? {
    let app = read(shared: shared)
    guard isShell(shared: app), let configured = app.privacyURL else { return nil }
    return URL(string: configured)
  }
}
