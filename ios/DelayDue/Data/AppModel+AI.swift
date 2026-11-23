import HybridKit

extension AppModel {
  static func side(_ source: AnswerSource?, reported: Bool) -> SourceChip.Side? {
    guard reported else { return .unknown }
    switch source {
    case .onDevice: return .device
    case .inCloud: return .cloud
    default: return nil
    }
  }

  func refreshLedger() async {
    var waiting: [String: Int] = [:]
    for job in jobs where job.isLive { waiting[job.feature, default: 0] += 1 }
    var counts = await ai.ledger.counts(waiting: waiting)
    var sent = await ai.ledger.bytesUp()
    for entry in await ai.ledger.store.entries() where entry.ok && entry.source == .inCloud && !AnswerSource.isReported(modelVersion: entry.modelName) {
      if let count = counts[entry.feature], count.cloud > 0 { counts[entry.feature]?.cloud -= 1 }
      sent -= entry.bytesUp
    }
    ledgerCounts = counts
    bytesUp = max(0, sent)
  }
}
