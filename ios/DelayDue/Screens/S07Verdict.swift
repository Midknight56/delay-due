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

  /// The sections the verdict uses: the reason's, the amount's and the claim limit's, once each.
  static func sections(_ verdict: CaseVerdict) -> [String] {
    let pack = CaseTables.pack
    let classSection = verdict.reason.flatMap { reason in pack.classes.first { $0.id == reason }?.section }
    let claimSection = pack.rules.first { $0.id == "claim_limit" }?.section
    return [classSection, verdict.amount?.section, verdict.deadline == nil ? nil : claimSection]
      .compactMap { $0 }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
  }

  /// The pack rules the verdict uses: each section it names, and the tier under the amount's section whose quoted
  /// words start with the amount (19(1) pays $700 under 19(1)(a)(ii)).
  static func usedRules(_ verdict: CaseVerdict) -> Set<String> {
    let named = sections(verdict)
    let tier = verdict.amount.flatMap { amount in amount.amounts.count == 1 ? (amount.section, money(amount.amounts[0])) : nil }
    return Set(CaseTables.pack.rules.filter { rule in
      if named.contains(rule.section) { return true }
      guard let tier else { return false }
      return rule.section.hasPrefix(tier.0 + "(") && rule.quotes.first?.hasPrefix(tier.1 + ",") == true
    }.map(\.id))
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
  @State private var why = Launch.showWhy
  @State private var send: AppModel.SendRequest?
  @State private var waitingForSignal = false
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
    .onChange(of: app.online) {
      guard app.online, waitingForSignal else { return }
      waitingForSignal = false
      send = nav.caseId.flatMap { app.secondRequest($0) }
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
    HStack(spacing: T.space.snug) {
      whyButton.fixedSize(horizontal: true, vertical: false)
      if !pick {
        Button(S.t("verdict.change")) { changing = true }.buttonStyle(.sandbagSecond).accessibilityIdentifier("verdict.change")
      }
    }
    if notice, record.cloudRead == nil, app.secondReaderEnabled {
      let off = busy || waitingForSignal || app.secondWaiting(id)
      Button {
        guard let request = app.secondRequest(id) else { return }
        if app.online { send = request } else { waitingForSignal = true }
      } label: {
        HStack(spacing: T.space.snug) {
          if off { SymbolIcon(T.icon.secondReaderOff) }
          Text(S.t("verdict.second"))
        }
        .accessibilityElement(children: .combine)
      }
      .buttonStyle(.sandbagSecond).disabled(off).accessibilityIdentifier("verdict.second")
    }
    if waitingForSignal || app.secondWaiting(id) {
      WaitCard(title: app.secondCredentialWaitLine(id) ?? S.t("verdict.waiting")).accessibilityIdentifier("verdict.waiting")
    }
    if app.secondFailed(id) {
      Text(S.t("verdict.second_failed")).font(T.small).foregroundStyle(T.p.secondText).accessibilityIdentifier("verdict.second_failed")
    }
    if why { RuleRows(uses: VerdictWords.usedRules(verdict)) }
  }
}

/// The ticket as a stacked pass: minutes late, the section line, the claim date and the sections on top; Compensation in
/// CAD and the amount on the stub under the tear line.
private struct Ticket: View {
  let record: DelayCase
  let verdict: CaseVerdict

  var body: some View {
    let pack = CaseTables.pack
    let amounts = verdict.amount?.amounts ?? []
    Pass {
      VStack(alignment: .leading, spacing: T.space.tight) {
        if let minutes = verdict.minutes {
          Text(minutes >= 0 ? S.t("verdict.late", ["hours": minutes / 60, "minutes": minutes % 60])
               : S.t("verdict.early", ["minutes": -minutes]))
            .font(T.flight).foregroundStyle(T.p.text).accessibilityIdentifier("verdict.minutes")
        }
        if amounts.count == 1 {
          Text(S.t("verdict.pays", ["section": pack.compensationArticle, "amount": VerdictWords.money(amounts[0])]))
            .font(T.body).foregroundStyle(T.p.text)
        }
        if !amounts.isEmpty, record.toldDaysBefore == "unsure", let line = verdict.amount?.reason.split(separator: "\n").last {
          Text(String(line)).font(T.body).foregroundStyle(T.p.text)
        }
        if let deadline = verdict.deadline {
          ClaimLine(date: Dates.medium(deadline.date)).padding(.top, T.space.snug)
          if deadline.leapDayAdjusted { Text(S.t("verdict.leap")).font(T.small).foregroundStyle(T.p.secondText) }
        }
        let sections = VerdictWords.sections(verdict)
        if !sections.isEmpty {
          Text(S.t("verdict.sections", ["sections": sections.joined(separator: ", ")])).font(T.small)
            .foregroundStyle(T.p.secondText)
        }
      }
    } tail: {
      VStack(alignment: .leading, spacing: T.space.tight) {
        PassLabel(text: S.t("verdict.compensation"))
        Text(VerdictWords.amount(verdict) ?? S.t("verdict.pending"))
          .font(amounts.count == 1 ? T.amount : T.moneyTotal).foregroundStyle(T.p.accentText)
          .minimumScaleFactor(0.5).lineLimit(amounts.count == 1 ? 1 : nil)
          .accessibilityIdentifier("verdict.amount")
      }
    }
    .accessibilityElement(children: .combine)
  }
}

/// "Claim by Nov 22, 2027": the words as a pass label over the date in the mono face. The words stay one string.
private struct ClaimLine: View {
  let date: String

  var body: some View {
    let line = S.t("verdict.claim", ["date": date])
    VStack(alignment: .leading, spacing: T.space.none) {
      if line.hasSuffix(date) {
        PassLabel(text: String(line.dropLast(date.count)).trimmingCharacters(in: .whitespaces))
        Text(date).font(T.money(17, .bold)).foregroundStyle(T.p.text)
      } else {
        Text(line).font(T.body).foregroundStyle(T.p.text)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(line)
    .accessibilityIdentifier("verdict.claim")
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

/// Why: each rule of the pack with its section (a link to the official page) in a mono box and its quoted words. A
/// rule this verdict uses sits in a green edged card with a check.
private struct RuleRows: View {
  /// Rule ids, from VerdictWords.usedRules.
  var uses: Set<String> = []

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      ForEach(CaseTables.pack.rules, id: \.id) { rule in
        let used = uses.contains(rule.id)
        VStack(alignment: .leading, spacing: T.space.snug) {
          section(rule, used: used)
          Text(rule.quotes.joined(separator: "\n")).font(T.small).foregroundStyle(T.p.secondText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(used ? T.gap : T.space.none)
        .overlay {
          if used { RoundedRectangle(cornerRadius: T.radius.field).strokeBorder(T.p.ok, lineWidth: T.stroke.pass) }
        }
      }
    }
    .accessibilityIdentifier("verdict.rules")
  }

  @ViewBuilder private func section(_ rule: ApprPack.Rule, used: Bool) -> some View {
    let words = S.t("verdict.rule", ["section": rule.section])
    let box = HStack(spacing: T.space.snug) {
      if used { SymbolIcon(T.icon.checked).foregroundStyle(T.p.ok) }
      Text(words).font(T.money(14, .bold, relativeTo: .footnote))
    }
    .padding(.horizontal, T.space.choice).padding(.vertical, T.space.menu)
    .overlay(RoundedRectangle(cornerRadius: T.radius.field).strokeBorder(T.p.text, lineWidth: T.stroke.pass))
    if let url = URL(string: rule.source) {
      Link(destination: url) { box.foregroundStyle(T.p.text) }.accessibilityLabel(words)
    } else {
      box.foregroundStyle(T.p.text)
    }
  }
}
