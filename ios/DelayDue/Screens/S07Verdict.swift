import DelayLogic
import HybridKit
import SwiftUI

/// The verdict words the Case page's status line and the Verdict sheet share (web S07Verdict exports).
enum VerdictWords {
  static let classes = ["control", "safety", "outside", "not_stated"]

  static func money(_ amount: Int) -> String {
    amount.formatted(.currency(code: "CAD").locale(Locale(identifier: "en_CA")).precision(.fractionLength(0)))
  }

  /// "Add the flight number and incident date first.", or nil when every verdict field is filled.
  static func missingLine(_ record: DelayCase) -> String? {
    let fields = record.missing
    guard !fields.isEmpty else { return nil }
    let names = fields.map { S.t("verdict.missing_\($0)") }
    return S.t("verdict.missing", ["fields": names.formatted(.list(type: .and).locale(Locale(identifier: "en")))])
  }

  static func amount(_ verdict: CaseVerdict) -> String? {
    guard let amount = verdict.amount else { return nil }
    switch amount.amounts.count {
    case 0: return S.t("verdict.zero", ["section": CaseTables.pack.compensationArticle])
    case 1: return money(amount.amounts[0])
    default: return S.t("verdict.both", ["large": money(amount.amounts[0]), "small": money(amount.amounts[1])])
    }
  }

  /// The Case page's Verdict line (web S04Case statuses.verdict).
  static func status(_ record: DelayCase) -> String? {
    if let line = missingLine(record) { return line }
    let verdict = CaseTables.pack.caseVerdict(record.facts)
    if let amount = amount(verdict) { return amount }
    if verdict.comparison?.needsPick == true { return S.t("verdict.differ") }
    if verdict.reason == "not_stated" { return S.t("verdict.no_reason") }
    if verdict.reason != nil { return S.t("verdict.flight_needed") }
    return record.noticeText?.isEmpty == false ? S.t("verdict.cannot_tell") : nil
  }

  static func says(_ read: CaseRead) -> String {
    read.readClass == "not_stated" ? S.t("verdict.no_reason")
      : S.t("verdict.says", ["quote": read.quote, "reason": S.t("verdict.class_\(read.readClass)")])
  }
}

/// S07 Verdict: the ticket (amount, minutes late, claim date, sections), the readers, the class pick, Why with the rule
/// rows, Change answer and Second reader. While a flight field is blank, only the missing line and Why show.
struct VerdictSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var changing = false
  @State private var why = false
  @State private var send: AppModel.SendRequest?
  @State private var busy = false

  var body: some View {
    CaseSheetFrame(section: .verdict) {
      if let id = nav.caseId, let record = app.caseRow(id) {
        if let missing = VerdictWords.missingLine(record) {
          CardBox { Text(missing).font(T.body).foregroundStyle(T.p.text) }.accessibilityIdentifier("verdict.missing")
          whyButton
          if why { RuleRows() }
        } else {
          details(id, record, CaseTables.pack.caseVerdict(record.facts))
        }
      }
    }
    .sheet(item: $send) { request in
      SendSheet(request: request, onSend: {
        send = nil
        guard let id = nav.caseId else { return }
        busy = true
        Task {
          _ = await app.queueSecondReader(id, request)
          busy = false
        }
      }, onNotNow: { send = nil })
      .environment(app)
    }
  }

  private var whyButton: some View {
    Button(S.t("verdict.why")) { why.toggle() }
      .buttonStyle(.sandbagSecond)
      .accessibilityIdentifier("verdict.why")
  }

  @ViewBuilder
  private func details(_ id: String, _ record: DelayCase, _ verdict: CaseVerdict) -> some View {
    let differ = verdict.comparison?.needsPick == true
    let notice = record.noticeText?.isEmpty == false
    let pick = changing || (differ && record.chosenClass == nil) || (notice && verdict.reason == nil && !differ)
    let picks = differ && !changing
      ? [record.deviceRead?.readClass, record.cloudRead?.readClass].compactMap { $0 }
        .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
      : VerdictWords.classes
    Ticket(record: record, verdict: verdict)
    if case .agree = verdict.comparison { ChipView(text: S.t("verdict.agree"), kind: .device) }
    if differ, let device = record.deviceRead, let cloud = record.cloudRead {
      Text(S.t("verdict.differ")).font(T.bodyBold).foregroundStyle(T.p.text)
      ReadBlock(label: S.t("verdict.device"), read: device)
      ReadBlock(label: S.t("verdict.cloud"), read: cloud)
      if let chosen = record.chosenClass {
        Text(S.t("verdict.your_choice", ["reason": S.t("verdict.class_\(chosen)")])).font(T.body).foregroundStyle(T.p.text)
      }
    } else if let read = [record.deviceRead, record.cloudRead].compactMap({ $0 }).first(where: { $0.readClass == verdict.reason }) {
      ReadBlock(label: nil, read: read)
    } else {
      Text(verdict.reason.map { $0 == "not_stated" ? S.t("verdict.no_reason")
             : S.t("verdict.your_choice", ["reason": S.t("verdict.class_\($0)")]) }
           ?? (notice ? S.t("verdict.cannot_tell") : S.t("verdict.no_reason")))
        .font(T.body).foregroundStyle(T.p.text).accessibilityIdentifier("verdict.read")
    }
    if pick {
      VStack(alignment: .leading, spacing: T.space.snug) {
        Text(S.t("verdict.choose")).font(T.bodyBold).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
        ForEach(picks, id: \.self) { value in
          Button(S.t("verdict.pick_\(value)")) {
            app.chooseClass(id, value)
            changing = false
          }
          .buttonStyle(.sandbagSecond).accessibilityIdentifier("verdict.pick_\(value)")
        }
      }
      .accessibilityElement(children: .contain)
    }
    whyButton
    if !pick {
      Button(S.t("verdict.change")) { changing = true }.buttonStyle(.sandbagSecond).accessibilityIdentifier("verdict.change")
    }
    if notice, record.cloudRead == nil, app.secondReaderEnabled {
      Button(S.t("verdict.second")) { send = app.secondRequest(id) }
        .buttonStyle(.sandbagSecond).disabled(busy || app.secondWaiting(id)).accessibilityIdentifier("verdict.second")
    }
    if app.secondWaiting(id) {
      WaitCard(title: S.t("verdict.waiting")).accessibilityIdentifier("verdict.waiting")
    }
    if app.secondFailed(id) {
      Text(S.t("verdict.second_failed")).font(T.small).foregroundStyle(T.p.secondText).accessibilityIdentifier("verdict.second_failed")
    }
    if why { RuleRows() }
  }
}

/// The ticket: Compensation in CAD and the amount on the stub; minutes late, the section line, the claim date and the
/// sections used on the details side.
private struct Ticket: View {
  let record: DelayCase
  let verdict: CaseVerdict

  var body: some View {
    let pack = CaseTables.pack
    let amounts = verdict.amount?.amounts ?? []
    let classSection = verdict.reason.flatMap { reason in pack.classes.first { $0.id == reason }?.section }
    let claimSection = pack.rules.first { $0.id == "claim_limit" }?.section
    let sections = [classSection, verdict.amount?.section, verdict.deadline == nil ? nil : claimSection]
      .compactMap { $0 }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    CardBox(raised: true) {
      VStack(alignment: .leading, spacing: T.space.tight) {
        Text(S.t("verdict.compensation")).font(T.small).foregroundStyle(T.p.secondText)
        Text(VerdictWords.amount(verdict) ?? S.t("verdict.pending")).font(T.moneyTotal).foregroundStyle(T.p.text)
          .accessibilityIdentifier("verdict.amount")
        if let minutes = verdict.minutes {
          Text(minutes >= 0 ? S.t("verdict.late", ["hours": minutes / 60, "minutes": minutes % 60])
               : S.t("verdict.early", ["minutes": -minutes]))
            .font(T.moneyBody).foregroundStyle(T.p.text).accessibilityIdentifier("verdict.minutes")
        }
        if amounts.count == 1 {
          Text(S.t("verdict.pays", ["section": pack.compensationArticle, "amount": VerdictWords.money(amounts[0])]))
            .font(T.body).foregroundStyle(T.p.text)
        }
        if !amounts.isEmpty, record.toldDaysBefore == "unsure", let line = verdict.amount?.reason.split(separator: "\n").last {
          Text(String(line)).font(T.body).foregroundStyle(T.p.text)
        }
        if let deadline = verdict.deadline {
          Text(S.t("verdict.claim", ["date": Dates.medium(deadline.date)])).font(T.body).foregroundStyle(T.p.text)
            .accessibilityIdentifier("verdict.claim")
          if deadline.leapDayAdjusted { Text(S.t("verdict.leap")).font(T.small).foregroundStyle(T.p.secondText) }
        }
        if !sections.isEmpty {
          Text(S.t("verdict.sections", ["sections": sections.joined(separator: ", ")])).font(T.small)
            .foregroundStyle(T.p.secondText)
        }
      }
    }
    .accessibilityElement(children: .combine)
  }
}

private struct ReadBlock: View {
  let label: String?
  let read: CaseRead

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      if let label { Text(label).font(T.bodyBold).foregroundStyle(T.p.text) }
      Text(VerdictWords.says(read)).font(T.body).foregroundStyle(T.p.text)
    }
    .accessibilityElement(children: .combine)
  }
}

/// Why: each rule of the pack with its section (a link to the official page) and its quoted words.
private struct RuleRows: View {
  var body: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      ForEach(CaseTables.pack.rules, id: \.id) { rule in
        VStack(alignment: .leading, spacing: T.space.tight) {
          if let url = URL(string: rule.source) {
            Link(S.t("verdict.rule", ["section": rule.section]), destination: url).font(T.bodyBold).foregroundStyle(T.p.accent)
          } else {
            Text(S.t("verdict.rule", ["section": rule.section])).font(T.bodyBold).foregroundStyle(T.p.text)
          }
          Text(rule.quotes.joined(separator: "\n")).font(T.small).foregroundStyle(T.p.text)
        }
      }
    }
    .accessibilityIdentifier("verdict.rules")
  }
}
