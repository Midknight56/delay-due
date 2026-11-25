import DelayLogic
import SwiftUI

/// S03 Cases: New delay, the Open and Done filter, and one row per case with its flight, date and state.
struct HomeScreen: View {
  let workspace: Workspace
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var done = Launch.filterDone
  @State private var saveFailed = false

  var body: some View {
    let rows = app.cases(done: done)
    ScrollView {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(S.t("cases.title")).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
        if saveFailed { ErrorLine(text: S.t("cases.save_failed")) }
        MainButton(title: S.t("cases.new"), id: "cases.new", icon: T.icon.plus) {
          guard let id = app.newCase() else { saveFailed = true; return }
          saveFailed = false
          done = false
          nav.caseId = id
        }
        HStack(spacing: T.space.snug) {
          FilterButton(title: S.t("cases.open"), chosen: !done) { done = false }
          FilterButton(title: S.t("cases.done"), chosen: done) { done = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(S.t("cases.filter"))
        .accessibilityIdentifier("cases.filter")
        if rows.isEmpty {
          VStack(spacing: T.gap) {
            EmptyTicket()
            Text(S.t(done ? "cases.empty_done" : "cases.empty_open")).font(T.body).foregroundStyle(T.p.secondText)
          }
          .frame(maxWidth: .infinity)
          .padding(.top, T.pad)
        } else {
          ForEach(rows) { record in
            CaseRow(record: record) { nav.caseId = record.id }
          }
        }
        #if DEBUG
        if ShellTestScenario.launched == .tabLayout { TabLayoutForm() }
        #endif
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding([.horizontal, .bottom], T.edge)
      // The tab shell provides the first part of the top inset.
      .padding(.top, T.edge - T.gap)
    }
    #if DEBUG
    .scrollDismissesKeyboard(ShellTestScenario.launched == .tabLayout ? .never : .automatic)
    .accessibilityIdentifier("test.tabs.form")
    #endif
  }
}

/// One case as a boarding pass: flight and day on top, the state chip at the right, and a stub with the days left.
struct CaseRow: View {
  let record: DelayCase
  var open: () -> Void
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    Button(action: open) {
      if let left = daysLeft {
        Pass { top } tail: { stub(left) }
      } else {
        Pass { top }
      }
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(record.done ? "cases.row.answered" : "cases.row.\(record.id)")
  }

  private var daysLeft: Int? {
    record.done ? nil : CaseTables.pack.daysLeft(incidentDate: record.day, today: Dates.today())
  }

  @ViewBuilder private var top: some View {
    if textSize.isAccessibilitySize {
      // At accessibility text sizes the chip moves under the flight, so no word is cut or split.
      VStack(alignment: .leading, spacing: T.space.tight) {
        CaseFlightLine(record: record)
        stateChip
      }
    } else {
      HStack(alignment: .top, spacing: T.gap) {
        VStack(alignment: .leading, spacing: T.space.tight) { CaseFlightLine(record: record) }
        Spacer(minLength: 0)
        stateChip
      }
    }
  }

  private var stateChip: some View {
    ChipView(text: S.t("cases.state_\(record.state)"), kind: record.done ? .device : .plain)
  }

  private func stub(_ left: Int) -> some View {
    HStack(spacing: T.gap) {
      Text(left < 0 ? S.t("cases.claim_passed") : S.t("cases.days_left", ["count": left]))
        .font(T.label).foregroundStyle(left < 0 ? T.p.error : T.p.secondText)
        .accessibilityIdentifier("cases.days_left")
      Spacer(minLength: 0)
      SymbolIcon(T.icon.chevronRight).foregroundStyle(T.p.secondText)
    }
  }
}

/// The flight number and day in the mono face, or the pending words while either is blank.
struct CaseFlightLine: View {
  let record: DelayCase

  var body: some View {
    if let flight = record.flight {
      Text(flight).font(T.flight).foregroundStyle(T.p.text)
    } else {
      Text(S.t("cases.no_flight")).font(T.bodyBold).foregroundStyle(T.p.text)
    }
    if let day = record.day.flatMap(CaseFlightLine.medium) {
      Text(day).font(T.money(14, .regular, relativeTo: .footnote)).foregroundStyle(T.p.secondText)
    } else {
      Text(S.t("cases.no_date")).font(T.small).foregroundStyle(T.p.secondText)
    }
  }

  /// 2026-10-04 as Oct 4, 2026, read in UTC as the web row does.
  static func medium(_ day: String) -> String? {
    let parse = DateFormatter()
    parse.locale = Locale(identifier: "en_US_POSIX")
    parse.timeZone = TimeZone(identifier: "UTC")
    parse.dateFormat = "yyyy-MM-dd"
    guard let date = parse.date(from: day) else { return nil }
    let show = DateFormatter()
    show.locale = Locale(identifier: "en_US")
    show.timeZone = TimeZone(identifier: "UTC")
    show.dateStyle = .medium
    return show.string(from: date)
  }
}

/// The empty list: a ticket with a clock, drawn in the theme colours.
struct EmptyTicket: View {
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: T.radius.card)
        .fill(T.p.surface)
        .overlay(RoundedRectangle(cornerRadius: T.radius.card).stroke(T.p.line, lineWidth: T.stroke.edge))
        .frame(width: 168, height: 96)
      Path { p in
        p.move(to: CGPoint(x: 120, y: 8))
        p.addLine(to: CGPoint(x: 120, y: 88))
      }
      .stroke(T.p.line, style: StrokeStyle(lineWidth: T.stroke.edge, dash: [4, 4]))
      .frame(width: 168, height: 96)
      ZStack {
        Circle().fill(T.p.background).overlay(Circle().stroke(T.p.main, lineWidth: T.stroke.edge * 2))
        Path { p in
          p.move(to: CGPoint(x: 22, y: 22))
          p.addLine(to: CGPoint(x: 22, y: 10))
          p.move(to: CGPoint(x: 22, y: 22))
          p.addLine(to: CGPoint(x: 31, y: 26))
        }
        .stroke(T.p.main, style: StrokeStyle(lineWidth: T.stroke.edge * 2, lineCap: .round))
      }
      .frame(width: 44, height: 44)
      .offset(x: -24)
    }
    .frame(width: 168, height: 96)
    .accessibilityHidden(true)
  }
}
