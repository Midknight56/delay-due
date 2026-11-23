import Observation
import SwiftUI

@MainActor @Observable
final class Nav {
  enum Sheet: String, Identifiable {
    case gate, preview, ledger, privacy, about, status, account, saveCopy, restore, older
    /// The case sheets S05 to S10, for the case in `caseId`.
    case flight, words, verdict, evidence, letter, reminders
    /// S11 Rule pack, and S12 a tariff card from it (the card in `cardId`).
    case pack
    var id: String { rawValue }
  }

  var tab: MainTab = .home
  var sheet: Sheet?
  /// The case the Case page shows over the Cases list; nil shows the list.
  var caseId: String?
  /// The tariff card the Rule pack page shows; nil shows the pack.
  var cardId: String?

  func close() { sheet = nil }
}
