import Foundation

extension ApprPack {
    /// The last day to claim: the day before the first anniversary. A 29 February incident takes 28 February as its
    /// anniversary in a year with no 29 February (the earlier day), and says so with `leapDayAdjusted`.
    public func claimBy(_ incidentDate: String) -> ClaimBy? {
        guard let day = CalendarDay.parse(incidentDate) else { return nil }
        let year = day.year + claimYears
        let adjusted = day.day > CalendarDay.daysIn(day.month, of: year)
        let anniversary = CalendarDay(year: year, month: day.month, day: adjusted ? CalendarDay.daysIn(day.month, of: year) : day.day)
        return ClaimBy(date: anniversary.adding(days: -claimDaysBefore).text, leapDayAdjusted: adjusted)
    }

    /// The airline's answer is due 30 days after the day it received the claim.
    public func answerDue(_ receivedOn: String) -> String? {
        CalendarDay.parse(receivedOn)?.adding(days: answerDays).text
    }
}
