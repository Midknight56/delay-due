import Observation
import SwiftUI

@MainActor @Observable
final class Nav {
  enum Sheet: String, Identifiable {
    case gate, preview, ledger, privacy, about, status, account, saveCopy, restore, older
    var id: String { rawValue }
  }

  var tab: MainTab = .home
  var sheet: Sheet?

  func close() { sheet = nil }
}
