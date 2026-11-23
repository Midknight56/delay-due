import Foundation

enum PersonalScan {
  private static let email = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/
  private static let phone = /\+?\d(?:[\s.()-]*\d){9,}/

  static func hit(_ text: String, values: [String] = []) -> Bool {
    if text.firstMatch(of: email) != nil || text.firstMatch(of: phone) != nil { return true }
    return values.contains { value in
      let field = value.trimmingCharacters(in: .whitespacesAndNewlines)
      return !field.isEmpty && text.localizedCaseInsensitiveContains(field)
    }
  }
}
