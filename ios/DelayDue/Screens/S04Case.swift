import DelayLogic
import SwiftUI

/// The six parts of a case, in the order the Case page shows them; each opens its own sheet (S05 to S10).
enum CaseSection: String, CaseIterable, Identifiable {
  case flight, words, verdict, evidence, letter, reminders
  var id: String { rawValue }
  var title: String { S.t("case.\(rawValue)") }

  var sheet: Nav.Sheet {
    switch self {
    case .flight: .flight
    case .words: .words
    case .verdict: .verdict
    case .evidence: .evidence
    case .letter: .letter
    case .reminders: .reminders
    }
  }
}

/// S04 Case: the flight line, then the six blocks in order. Each says Not filled yet until its sheet fills it.
struct CaseScreen: View {
  let caseId: String
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav

  var body: some View {
    VStack(spacing: T.space.none) {
      Header(title: S.t("case.title")) {
        Button { nav.caseId = nil } label: { BackLabel(text: S.t("common.back")) }
          .accessibilityIdentifier("case.back")
      }
      ScrollView {
        VStack(alignment: .leading, spacing: T.gap) {
          if let record = app.cases.first(where: { $0.id == caseId }) {
            Pass { VStack(alignment: .leading, spacing: T.space.tight) { CaseFlightLine(record: record) } }
            VStack(alignment: .leading, spacing: T.space.none) {
              ForEach(Array(CaseSection.allCases.enumerated()), id: \.element) { index, section in
                step(section, record, first: index == 0, last: index == CaseSection.allCases.count - 1)
              }
            }
            .padding(.vertical, T.space.tight)
            .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.card))
            .overlay(RoundedRectangle(cornerRadius: T.radius.card).strokeBorder(T.p.line, lineWidth: T.stroke.pass))
          } else {
            Text(S.t("case.missing")).font(T.body).foregroundStyle(T.p.text)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(T.edge)
      }
    }
  }

  /// One step on the case line: its mark on the line, its name and status, and a chevron. The words carry the state,
  /// so the mark is only a second sign.
  private func step(_ section: CaseSection, _ record: DelayCase, first: Bool, last: Bool) -> some View {
    let mark = mark(section, record)
    return Button { nav.sheet = section.sheet } label: {
      HStack(alignment: .top, spacing: T.gap) {
        StepMarkView(mark: mark).padding(.top, T.space.tight)
        VStack(alignment: .leading, spacing: T.space.tight) {
          Text(section.title).font(T.bodyBold).foregroundStyle(T.p.text)
          Text(status(section, record) ?? S.t("case.empty")).font(mark == .waiting ? T.smallBold : T.small)
            .foregroundStyle(mark == .waiting ? T.p.accentText : T.p.secondText)
        }
        Spacer(minLength: 0)
        SymbolIcon(T.icon.chevronRight).foregroundStyle(T.p.secondText).padding(.top, T.space.tight)
      }
      .padding(.horizontal, T.space.choice).padding(.vertical, T.space.menu)
      .background { CaseLine(first: first, last: last) }
      .overlay(alignment: .top) {
        if !first {
          Rectangle().fill(T.p.hair).frame(height: T.stroke.hairline)
            .padding(.leading, T.space.choice + T.size.mark + T.gap)
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("case.\(section.rawValue)")
  }

  /// Done when the step holds what it needs. The verdict waits while its line asks for something; an empty step has
  /// no status. My pick for the board's three marks.
  private func mark(_ section: CaseSection, _ record: DelayCase) -> StepMark {
    switch section {
    case .verdict:
      if VerdictWords.missingLine(record) == nil,
         VerdictWords.amount(CaseTables.pack.caseVerdict(record.facts)) != nil { return .done }
      return VerdictWords.status(record, cannotRead: app.cannotReadWords) == nil ? .notStarted : .waiting
    case .flight: return record.flight == nil ? .notStarted : .done
    case .words: return record.noticeText?.isEmpty == false ? .done : .notStarted
    case .evidence: return app.evidence(record.id).isEmpty ? .notStarted : .done
    case .letter: return record.sentOn == nil ? .notStarted : .done
    case .reminders: return record.done ? .done : .notStarted
    }
  }

  /// The line under each block (web S04Case statuses); nil says Not filled yet.
  private func status(_ section: CaseSection, _ record: DelayCase) -> String? {
    switch section {
    case .flight: record.flight
    case .words: record.noticeText?.isEmpty == false ? S.t("words.saved") : nil
    case .verdict: VerdictWords.status(record, cannotRead: app.cannotReadWords)
    case .evidence: app.evidenceSummary(record.id)
    case .reminders: app.reminderSummary(record)
    case .letter: record.sentLine
    }
  }
}

/// The case line through the step marks: from the top of a row to its mark, and from the mark to the bottom, so the
/// rows join into one unbroken line.
private struct CaseLine: View {
  var first: Bool
  var last: Bool

  var body: some View {
    GeometryReader { box in
      let x = T.space.choice + T.size.mark / 2
      let y = T.space.menu + T.space.tight + T.size.mark / 2
      Path { p in
        if !first { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: y)) }
        if !last { p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x, y: box.size.height)) }
      }
      .stroke(T.p.line, lineWidth: T.stroke.edge)
    }
    .accessibilityHidden(true)
  }
}
