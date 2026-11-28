import HybridKit
import SwiftUI

/// S22 Ledger: prove the hybrid split with counts. One row for each feature, then the jobs.
struct LedgerScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav

  var body: some View {
    ScreenFrame(title: S.t("ledger.title"), close: { nav.close() }, closeLabel: S.t("common.back")) {
      ForEach(Set(app.ledgerCounts.keys).union([AIService.probe]).sorted(), id: \.self) { id in
        let name = S.featureName(id)
        let c = app.ledgerCounts[id] ?? LedgerCounts()
        CardBox {
          VStack(alignment: .leading, spacing: T.space.snug) {
            Text(name).font(T.bodyBold).foregroundStyle(T.p.text)
            HStack(alignment: .top, spacing: T.space.tight) {
              cell(c.device, S.t("ledger.device"))
              cell(c.cloud, S.t("ledger.cloud"))
              cell(c.waiting, S.t("ledger.waiting"))
              cell(c.rejected, S.t("ledger.rejected"))
            }
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(S.t("ledger.row_label", ["name": name, "device": c.device, "cloud": c.cloud, "waiting": c.waiting, "rejected": c.rejected]))
      }
      if app.hasUnreportedLedgerAnswer {
        Text("\(S.t("chip.unknown")). \(S.t("ledger.unreported"))").font(T.small).foregroundStyle(T.p.secondText)
      }
      SectionTitle(S.t("ledger.jobs"))
      if app.jobs.isEmpty { Text(S.t("ledger.none")).font(T.body).foregroundStyle(T.p.secondText) }
      ForEach(app.jobs) { j in job(j) }
    }
    .task { await app.refreshJobs() }
  }

  private func cell(_ n: Int, _ label: String) -> some View {
    VStack(spacing: T.space.hair) {
      Text(String(n)).font(T.moneyTotal).foregroundStyle(T.p.text)
      Text(label).font(T.small).foregroundStyle(T.p.secondText).multilineTextAlignment(.center).minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity)
  }

  /// Why Try now is greyed: no signal, or the cloud asked for a wait that is not over.
  private func tryNowWhy(_ j: CloudJob) -> String? {
    if !app.online { return S.t("chip.offline") }
    if j.nextTryAt > Date(), j.status == .waitingQuota { return S.t("ledger.next_try", ["time": Dates.clock(j.nextTryAt)]) }
    return nil
  }

  private func job(_ j: CloudJob) -> some View {
    CardBox {
      VStack(alignment: .leading, spacing: T.pad) {
        HStack {
          Text(S.featureName(j.feature)).font(T.bodyBold).foregroundStyle(T.p.text)
          Spacer()
          Text(Bytes.text(j.bytes)).font(T.moneyNote).foregroundStyle(T.p.secondText)
        }
        Text(app.jobState(j)).font(T.small).foregroundStyle(j.status == .failed || j.status == .blocked ? T.p.error : T.p.text)
        if let note = app.jobNote(j) { Text(note).font(T.small).foregroundStyle(T.p.error).accessibilityIdentifier("job.uncertain.\(j.id)") }
        if let error = j.lastError {
          Text(S.t("ledger.last_error", ["error": errorWords(error)])).font(T.small).foregroundStyle(T.p.secondText)
        }
        if j.deviceId == app.prefs.deviceId {
          if app.canTryNow(j) {
            MainButton(title: S.t("ledger.try_now"), id: "ledger.try_now.\(j.id)", why: tryNowWhy(j)) { Task { await app.tryNow(j.id) } }
          }
          HStack(spacing: T.gap) {
            if j.status == .waiting || j.status == .waitingQuota { Button(S.t("common.cancel")) { Task { await app.cancelJob(j.id) } }.buttonStyle(.sandbagSecond) }
            if j.status == .failed { Button(S.t("ledger.retry")) { Task { await app.tryNow(j.id) } }.buttonStyle(.sandbag) }
          }
        }
      }
    }
  }

  private func errorWords(_ error: FailureKind) -> String {
    switch error {
    case .rateLimited: S.t("ledger.error_rate_limit")
    case .serverBusy: S.t("ledger.error_busy")
    case .offline: S.t("wait.signal")
    case .unauthenticated: S.t("ledger.blocked")
    case .cloudOff: S.t("err.cloud_help_off")
    case .appCheck, .forbidden, .badRequest, .guardrail, .modeForbidden: S.t("err.cloud_refused")
    case .tooLarge, .contextTooLong: S.t("ledger.error_too_long")
    case .declined: S.t("ledger.cancelled")
    default: S.t("gate.no_answer")
    }
  }
}

/// Where data lives and the app version.
struct AboutScreen: View {
  @Environment(Nav.self) private var nav

  private var version: String {
    let info = Bundle.main.infoDictionary
    return S.t("about.build", ["v": AppInfo.version, "n": info?["CFBundleVersion"] as? String ?? "1"])
  }

  var body: some View {
    ScreenFrame(title: S.t("about.title"), close: { nav.close() }, closeLabel: S.t("common.back")) {
      note(S.t("about.data_title"), S.t("about.data"))
      note(S.t("about.appcheck_title"), S.t("about.appcheck"))
      note(nil, S.t("about.licence"))
      note(nil, S.t("about.fonts"))
      note(nil, S.t("about.version", ["v": version]))
    }
  }

  private func note(_ title: String?, _ body: String) -> some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      if let title { Text(title).font(T.bodyBold).foregroundStyle(T.p.text) }
      Text(body).font(T.body).foregroundStyle(T.p.secondText)
    }
  }
}
