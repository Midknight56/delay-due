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
    ScrollView {
      VStack(alignment: .leading, spacing: T.gap) {
        HStack(spacing: T.gap) {
          Text(S.t("case.title")).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
          Spacer(minLength: 0)
          Button(S.t("common.back")) { nav.caseId = nil }
            .buttonStyle(QuietButtonStyle()).accessibilityIdentifier("case.back")
        }
        if let record = app.cases.first(where: { $0.id == caseId }) {
          VStack(alignment: .leading, spacing: T.space.tight) { CaseFlightLine(record: record) }
          ForEach(CaseSection.allCases) { section in
            Button { nav.sheet = section.sheet } label: {
              CardBox {
                HStack(spacing: T.gap) {
                  VStack(alignment: .leading, spacing: T.space.tight) {
                    Text(section.title).font(T.bodyBold).foregroundStyle(T.p.text)
                    Text(status(section, record) ?? S.t("case.empty")).font(T.small).foregroundStyle(T.p.secondText)
                  }
                  Spacer(minLength: 0)
                  Image(systemName: T.icon.chevronRight).foregroundStyle(T.p.secondText).accessibilityHidden(true)
                }
              }
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("case.\(section.rawValue)")
          }
        } else {
          Text(S.t("case.missing")).font(T.body).foregroundStyle(T.p.text)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(T.edge)
    }
  }

  /// The line under each block (web S04Case statuses); nil says Not filled yet.
  private func status(_ section: CaseSection, _ record: DelayCase) -> String? {
    switch section {
    case .flight: record.flight
    case .words: record.noticeText?.isEmpty == false ? S.t("words.saved") : nil
    case .verdict: VerdictWords.status(record)
    case .evidence: app.evidenceSummary(record.id)
    case .reminders: app.reminderSummary(record)
    case .letter: record.sentLine
    }
  }
}
