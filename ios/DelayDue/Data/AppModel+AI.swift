import HybridKit

extension AppModel {
  func runCloud(_ spec: FeatureSpec, prompt: String, waitID: String,
                check: @escaping @Sendable (String) -> CheckResult = { _ in .pass }) async -> RunOutcome<String> {
    defer { credentialWaitLines.removeValue(forKey: waitID) }
    return await AIService.$reportCredentialWait.withValue({
      self.credentialWaitLines[waitID] = self.linker?.currentUID == nil
        ? S.t("wait.sign_in") : S.t("wait.cloud_pending")
    }) {
      await ai.router.run(spec, prompt: prompt, check: check)
    }
  }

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
    var hasUnreportedAnswer = false
    for entry in await ai.ledger.store.entries() where entry.ok && entry.source == .inCloud && !AnswerSource.isReported(modelVersion: entry.modelName) {
      hasUnreportedAnswer = true
      if let count = counts[entry.feature], count.cloud > 0 { counts[entry.feature]?.cloud -= 1 }
      sent -= entry.bytesUp
    }
    ledgerCounts = counts
    hasUnreportedLedgerAnswer = hasUnreportedAnswer
    bytesUp = max(0, sent)
  }
}
