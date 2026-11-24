import Foundation
import HybridKit

/// The send scan, as web and Android: a current personal value, then an email, then a phone number, then each code in
/// the app's `tables/personal_codes.json` order. Codes match in any case with ASCII word boundaries, and a whole match
/// allow pattern skips just that one candidate.
nonisolated struct PersonalScan: @unchecked Sendable {
  struct Code {
    let name: String
    let regex: NSRegularExpression
    let allow: [NSRegularExpression]
  }

  private struct Entry: Decodable {
    let name: String
    let pattern: String
    var allow: [String]?
  }

  let codes: [Code]

  init(codes: [Code] = []) {
    self.codes = codes
  }

  /// The app's code table. A missing or broken table stops the app start, as on Android and web.
  static func load(shared: URL) throws -> PersonalScan {
    do {
      return try PersonalScan(table: Data(contentsOf: shared.appending(path: "tables/personal_codes.json")))
    } catch {
      throw DomainFiles.LoadError.invalid(file: "personal_codes.json", reason: error.localizedDescription)
    }
  }

  init(table: Data) throws {
    codes = try JSONDecoder().decode([Entry].self, from: table).map { entry in
      Code(name: entry.name, regex: try PersonalMatch.code(entry.pattern), allow: try (entry.allow ?? []).map(PersonalMatch.allow))
    }
  }

  /// The first finding: "value", "email", "phone" or a code's name. Nil when the text is clean.
  func finding(_ text: String, values: [String] = []) -> String? {
    if values.contains(where: { PersonalMatch.contains($0, in: text) }) { return "value" }
    if PersonalMatch.finds(Self.email, in: text) { return "email" }
    if PersonalMatch.finds(Self.phone, in: text) { return "phone" }
    return codes.first { PersonalMatch.finds($0.regex, allow: $0.allow, in: text) }?.name
  }

  func hit(_ text: String, values: [String] = []) -> Bool {
    finding(text, values: values) != nil
  }

  // The shell's email rule, the same as Android's: ASCII word characters and digits.
  private static let email = try! NSRegularExpression(pattern: #"[A-Za-z0-9_.+-]+@[A-Za-z0-9_-]+\.[A-Za-z0-9_.]+"#)
  // The shared rule (shared/logic/personalScan.ts): 10 or more digits with only spaces, dots, brackets or hyphens.
  private static let phone = try! NSRegularExpression(pattern: #"\+?[0-9](?:[\s.()-]*[0-9]){9,}"#)
}
