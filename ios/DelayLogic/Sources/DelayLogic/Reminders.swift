import Foundation

public enum ReminderEdit: String, Sendable {
    case sent, received, answered
}

public struct ReminderDates: Sendable {
    public let incident: String?
    public let sent: String?
    public let received: String?
    public let answered: String?

    public init(incident: String? = nil, sent: String? = nil, received: String? = nil, answered: String? = nil) {
        self.incident = incident
        self.sent = sent
        self.received = received
        self.answered = answered
    }

    public var receipt: String? { received ?? sent }

    public func allows(_ edit: ReminderEdit, day: String, complete: Bool, isAnswered: Bool) -> Bool {
        guard CalendarDay.parse(day) != nil else { return false }
        if edit == .received {
            guard let sent, day >= sent else { return false }
            return answered.map { day <= $0 } ?? true
        }
        guard answered == nil, !isAnswered else { return false }
        switch edit {
        case .sent: return sent == nil && complete
        case .answered:
            guard let sent, let receipt else { return false }
            return day >= sent && day >= receipt
        case .received: return false
        }
    }
}

public struct CaseReminders: Sendable {
    public enum State: String, Sendable { case none, soon, overdue }

    public let claim: String?
    public let claimLeapAdjusted: Bool
    public let answer: String?
    public let state: State
}

extension ApprPack {
    private func deadlines(_ dates: ReminderDates) -> (ClaimBy?, String?) {
        (dates.incident.flatMap(claimBy), dates.receipt.flatMap(answerDue))
    }

    public func reminders(_ dates: ReminderDates, today: String) -> CaseReminders {
        let (claim, answer) = deadlines(dates)
        let pending = [dates.sent == nil ? claim?.date : nil, dates.answered == nil ? answer : nil]
            .compactMap { $0 }.compactMap(CalendarDay.parse).min()
        let state: CaseReminders.State
        if let today = CalendarDay.parse(today), let pending {
            state = pending < today ? .overdue : pending <= today.adding(days: 14) ? .soon : .none
        } else {
            state = .none
        }
        return CaseReminders(claim: claim?.date, claimLeapAdjusted: claim?.leapDayAdjusted ?? false,
                             answer: answer, state: state)
    }

    public func reminderCalendar(_ caseId: String, _ dates: ReminderDates, generatedAt: String) -> String? {
        let (claim, answer) = deadlines(dates)
        if let claim { return remindersIcs(caseId: caseId, claimBy: claim.date, answerDue: answer, generatedAt: generatedAt) }
        // The existing writer requires a claim date. Keep its validation and remove that event for an answer only file.
        guard let answer, var ics = remindersIcs(caseId: caseId, claimBy: answer, answerDue: answer, generatedAt: generatedAt),
              let start = ics.range(of: "BEGIN:VEVENT\r\n"),
              let end = ics.range(of: "END:VEVENT\r\n", range: start.upperBound..<ics.endIndex) else { return nil }
        ics.removeSubrange(start.lowerBound..<end.upperBound)
        return ics
    }
}
