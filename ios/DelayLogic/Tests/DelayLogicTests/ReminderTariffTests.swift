import Testing
@testable import DelayLogic

struct ReminderTariffTests {
    @Test func leapClaimAndPendingAnswerUseCalendarDays() throws {
        let pack = try ApprPack(shared: Fixtures.shared)
        let draft = ReminderDates(incident: "2024-02-29")
        let claim = pack.reminders(draft, today: "2025-02-13")
        #expect(claim.claim == "2025-02-27")
        #expect(claim.claimLeapAdjusted)
        #expect(claim.state == .soon)
        #expect(pack.reminders(draft, today: "2025-02-12").state == .none)
        #expect(pack.reminders(draft, today: "2025-02-28").state == .overdue)

        let sent = ReminderDates(incident: "2024-02-29", sent: "2024-03-01", received: "2024-03-03")
        #expect(pack.reminders(sent, today: "2024-04-02").answer == "2024-04-02")
        #expect(pack.reminders(sent, today: "2024-04-03").state == .overdue)
        let answered = ReminderDates(incident: "2024-02-29", sent: "2024-03-01", answered: "2024-03-04")
        #expect(pack.reminders(answered, today: "2026-01-01").state == .none)
    }

    @Test func answerOnlyCalendarKeepsTheStableEventIdentifier() throws {
        let pack = try ApprPack(shared: Fixtures.shared)
        let dates = ReminderDates(sent: "2026-01-31")
        let ics = try #require(pack.reminderCalendar("case123", dates, generatedAt: "2026-02-01T01:02:03.456Z"))
        #expect(ics.contains("UID:case123-answer-due@delay-due\r\n"))
        #expect(ics.contains("DTSTART;VALUE=DATE:20260302\r\n"))
        #expect(!ics.contains("claim-by"))
        #expect(pack.reminderCalendar("case123", ReminderDates(), generatedAt: "2026-02-01T01:02:03Z") == nil)
    }

    @Test func datesCannotReverseTheClaimTimeline() {
        let draft = ReminderDates()
        #expect(!draft.allows(.sent, day: "2026-01-01", complete: false, isAnswered: false))
        #expect(!draft.allows(.sent, day: "2026-02-30", complete: true, isAnswered: false))
        let dates = ReminderDates(sent: "2026-01-02", received: "2026-01-04", answered: "2026-01-06")
        #expect(!dates.allows(.received, day: "2026-01-01", complete: true, isAnswered: true))
        #expect(!dates.allows(.received, day: "2026-01-07", complete: true, isAnswered: true))
        #expect(dates.allows(.received, day: "2026-01-06", complete: true, isAnswered: true))
        let sent = ReminderDates(sent: "2026-01-02", received: "2026-01-04")
        #expect(!sent.allows(.answered, day: "2026-01-03", complete: true, isAnswered: false))
        #expect(sent.allows(.answered, day: "2026-01-04", complete: true, isAnswered: false))
    }

    @Test func tariffChecksExactQuotesAndRepairsPageNumbers() {
        let rows = [
            TariffQuote(topic: " Baggage ", quote: "Two bags", page: 1),
            TariffQuote(topic: "Meals", quote: "Hot meals", page: 3),
            TariffQuote(topic: "Invented", quote: "Two  bags", page: nil),
            TariffQuote(topic: " ", quote: "Two bags", page: nil),
            TariffQuote(topic: "Blank", quote: " ", page: nil),
            TariffQuote(topic: "Spacing", quote: "é x", page: nil),
        ]
        let result = checkTariffQuotes("Hot meals\u{c}Two bags e\u{301} x\u{c}Hot meals", rows, paged: true)
        #expect(result.cards == [
            TariffQuote(topic: "Baggage", quote: "Two bags", page: 2),
            TariffQuote(topic: "Meals", quote: "Hot meals", page: 3),
        ])
        #expect(result.dropped == 4)
        #expect(checkTariffQuotes("Two bags", [rows[0]], paged: false).cards.first?.page == 1)
    }
}
