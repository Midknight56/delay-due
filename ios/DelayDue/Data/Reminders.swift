import DelayLogic
import Foundation
import HybridKit

extension DelayCase {
  var sentLine: String? {
    sentOn.map { S.t("reminders.sent_on") + " " + Dates.medium($0) }
  }

  var reminderDates: ReminderDates {
    ReminderDates(incident: incidentDate, sent: sentOn, received: receivedOn, answered: answeredOn)
  }

  var missingVerdictLine: String? {
    guard !missing.isEmpty else { return nil }
    let fields = ListFormatter.localizedString(byJoining: missing.map { S.t("verdict.missing_\($0)") })
    return S.t("verdict.missing", ["fields": fields])
  }
}

extension AppModel {
  func reminders(_ row: DelayCase) -> CaseReminders {
    CaseTables.pack.reminders(row.reminderDates, today: today())
  }

  func reminderSummary(_ row: DelayCase) -> String {
    if row.done { return S.t("cases.state_answered") }
    let due = reminders(row)
    if due.state != .none { return S.t("reminders.\(due.state.rawValue)") }
    guard let date = due.answer ?? due.claim else { return S.t("reminders.none") }
    return S.t(due.answer == nil ? "reminders.claim_by" : "reminders.answer_due") + " " + Dates.medium(date)
  }

  func reminderCalendar(_ row: DelayCase) -> String? {
    CaseTables.pack.reminderCalendar(row.id, row.reminderDates, generatedAt: Dates.stamp())
  }

  func saveReminder(_ id: String, _ edit: ReminderEdit, day: String) -> Bool {
    guard !deletingData, !accountSwitching, workspace != nil, let row = caseRow(id),
          row.reminderDates.allows(edit, day: day, complete: row.missing.isEmpty, isAnswered: row.done) else { return false }
    return updateCase(id) { record in
      guard (record["revision"]?.numberValue ?? 1) < 1_000_000 else { return false }
      record["\(edit.rawValue)_on"] = .string(day)
      switch edit {
      case .sent:
        record["received_on"] = .string(day)
        record["state"] = .string("sent")
      case .received: break
      case .answered:
        record["state"] = .string("answered")
      }
      return true
    }
  }
}
