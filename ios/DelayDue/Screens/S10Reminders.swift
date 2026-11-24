import DelayLogic
import SwiftUI
import UniformTypeIdentifiers

struct RemindersSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav

  var body: some View {
    CaseSheetFrame(section: .reminders) {
      if let id = nav.caseId, let row = app.caseRow(id) {
        ReminderForm(row: row).id(id)
      } else {
        Text(S.t("case.missing")).font(T.body).foregroundStyle(T.p.text)
      }
    }
  }
}

private struct ReminderForm: View {
  @Environment(AppModel.self) private var app
  let row: DelayCase
  @State private var error: String?
  @State private var calendar: ReminderCalendarFile?
  @State private var exporting = false

  var body: some View {
    let dates = app.reminders(row)
    VStack(alignment: .leading, spacing: T.gap) {
      Text(S.t("reminders.\(dates.state.rawValue)")).font(T.body)
      if let claim = dates.claim {
        deadline("reminders.claim_by", day: claim, hint: dates.claimLeapAdjusted ? "reminders.leap_day" : nil)
      }
      if let answer = dates.answer {
        deadline("reminders.answer_due", day: answer, hint: "reminders.after_receipt")
      }
      if dates.claim != nil || dates.answer != nil {
        Button(S.t("reminders.calendar"), action: exportCalendar).buttonStyle(.sandbagSecond)
      }
      if let sent = row.sentLine { ReminderSentLine(state: row.state, sent: sent) }
      if let answered = row.answeredOn { dateLine("reminders.answered_on", day: answered) }
      if let receipt = row.reminderDates.receipt, row.sentOn != nil {
        dateAction(.received, action: "reminders.save_received", day: receipt).id(receipt)
      }
      if !row.done {
        if row.sentOn != nil {
          dateAction(.answered, action: "reminders.mark_answered", day: app.today())
        } else if let missing = row.missingVerdictLine {
          Text(missing).font(T.small).foregroundStyle(T.p.secondText)
        } else {
          dateAction(.sent, action: "reminders.mark_sent", day: app.today())
        }
      }
      if let error { ErrorLine(text: S.t(error)) }
    }
    .foregroundStyle(T.p.text)
    .fileExporter(isPresented: $exporting, document: calendar, contentType: ReminderCalendarFile.type,
                  defaultFilename: S.t("app.name") + " " + S.t("case.reminders")) { result in
      if case .failure = result { error = "reminders.calendar_failed" }
    }
  }

  private func dateLine(_ key: String, day: String) -> some View {
    Text(S.t(key) + " " + Dates.medium(day)).font(T.small)
  }

  private func deadline(_ label: String, day: String, hint: String?) -> some View {
    CardBox {
      VStack(alignment: .leading, spacing: T.space.tight) {
        SectionTitle(S.t(label))
        Text(Dates.medium(day)).font(T.body)
        if let hint { Text(S.t(hint)).font(T.small).foregroundStyle(T.p.secondText) }
      }
    }
  }

  private func dateAction(_ edit: ReminderEdit, action: String, day: String) -> some View {
    ReminderDateAction(label: S.t("reminders.\(edit.rawValue)_on"), action: action, day: day) { day in
      error = app.saveReminder(row.id, edit, day: day) ? nil : "reminders.save_failed"
    }
  }

  private func exportCalendar() {
    guard let text = app.reminderCalendar(row) else {
      error = "reminders.calendar_failed"
      return
    }
    error = nil
    calendar = ReminderCalendarFile(data: Data(text.utf8))
    exporting = true
  }
}

struct ReminderSentLine: View {
  let state: String
  let sent: String

  var body: some View {
    Text(S.t("cases.state_\(state)")).font(T.smallBold).accessibilityIdentifier("reminders.case_state")
    Text(sent).font(T.small).accessibilityIdentifier("reminders.sent_on")
  }
}

struct ReminderDateAction: View {
  let label: String
  let action: String
  @State var day: String
  /// Outlined where another button is the screen's main one (Share on the Letter sheet).
  var kind: SandbagKind = .main
  let save: (String) -> Void

  var body: some View {
    ReminderDayPicker(label: label, day: $day)
    MainButton(title: S.t(action), id: action, kind: kind) { save(day) }
  }
}

/// Keep the picker on the same Gregorian day when the phone's time zone changes.
struct ReminderDayPicker: View {
  let label: String
  @Binding var day: String
  @Environment(\.dynamicTypeSize) private var textSize

  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }

  var body: some View {
    let selection = Binding {
      guard let value = CalendarDay.parse(day),
            let date = calendar.date(from: DateComponents(year: value.year, month: value.month, day: value.day))
      else { return Date.now }
      return date
    } set: { date in
      day = Dates.today(date)
    }
    let picker = DatePicker(label, selection: selection, displayedComponents: .date)
      .environment(\.calendar, calendar)
      .environment(\.timeZone, calendar.timeZone)
      .font(T.body)
    if textSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: T.space.snug) {
        Text(label).font(T.body).accessibilityHidden(true)
        picker.labelsHidden()
      }
    } else {
      picker
    }
  }
}

nonisolated private struct ReminderCalendarFile: FileDocument {
  static let type = UTType(filenameExtension: "ics") ?? .calendarEvent
  static var readableContentTypes: [UTType] { [type] }
  let data: Data

  init(data: Data) { self.data = data }

  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
    self.data = data
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}
