import Foundation
import HybridKit

/// Values saved in the private table that the send check holds, as web (storedPersonalValues in
/// shell/web/src/data/schemas.ts) and Android (PrivateData.records). Private rows are read whatever the field name,
/// so each value must look like typed text: 4 characters or more (3 with a digit), not a whole record id, not an
/// enum word of the app's schemas.
nonisolated enum PrivateValues {
  /// The shell's own private rows hold settings such as "unknown", "up" or a country code, never text a person typed.
  static let shellRows: Set<String> = ["prefs", "consent", "payload_log"]

  /// Every string in any "enum" array of the schemas, in lower case.
  static func enumWords(_ schemas: some Sequence<JSONValue>) -> Set<String> {
    var words: Set<String> = []
    func find(_ value: JSONValue) {
      switch value {
      case let .array(items): items.forEach(find)
      case let .object(fields):
        for (key, item) in fields {
          if key == "enum", case let .array(list) = item {
            for word in list { if let text = word.stringValue { words.insert(text.lowercased()) } }
          }
          find(item)
        }
      default: break
      }
    }
    schemas.forEach(find)
    return words
  }

  /// The typed text in the private rows (keys `<kind>/<id>`), nested objects and arrays included, the shell's own rows
  /// left out.
  static func values(_ rows: [String: JSONValue], enumWords: Set<String>) -> [String] {
    var values: Set<String> = []
    func collect(_ value: JSONValue) {
      switch value {
      case let .string(string):
        let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed(text, enumWords: enumWords) { values.insert(text) }
      case let .array(items): items.forEach(collect)
      case let .object(fields): fields.values.forEach(collect)
      default: break
      }
    }
    for (key, value) in rows where !shellRows.contains(String(key.prefix { $0 != "/" })) { collect(value) }
    return Array(values)
  }

  static func typed(_ text: String, enumWords: Set<String>) -> Bool {
    let floor = text.contains { ("0"..."9").contains($0) } ? 3 : 4
    guard text.utf16.count >= floor, !enumWords.contains(text.lowercased()) else { return false }
    return recordId.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) == nil
  }

  // A UUID, or the kit's 26 character id with at least one letter and one digit, in any case (web's recordId).
  private static let recordId = try! NSRegularExpression(
    pattern: #"^(?:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|(?=[0-9A-Z]*[A-Z])(?=[0-9A-Z]*[0-9])[0-9A-HJKMNP-TV-Z]{26})$"#,
    options: .caseInsensitive)
}
