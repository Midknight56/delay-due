import Foundation

private let utcTimestamp = try! NSRegularExpression(
    pattern: #"^([0-9]{4}-[0-9]{2}-[0-9]{2})T([01][0-9]|2[0-3]):([0-5][0-9]):([0-5][0-9])(?:\.[0-9]+)?Z$"#
)

extension ApprPack {
    /// A calendar file with an all day event for the claim by date and, once the receipt day is known, the answer due
    /// date. Event ids come from the case id and the kind, so a new file updates the same events. Lines end in CRLF.
    public func remindersIcs(caseId: String, claimBy: String, answerDue: String?, generatedAt: String) -> String? {
        let ns = generatedAt as NSString
        let whole = NSRange(caseId.startIndex..., in: caseId)
        guard recordId.firstMatch(in: caseId, range: whole)?.range == whole,
              let stampMatch = utcTimestamp.firstMatch(in: generatedAt, range: NSRange(location: 0, length: ns.length)),
              CalendarDay.parse(ns.substring(with: stampMatch.range(at: 1))) != nil,
              CalendarDay.parse(claimBy) != nil, answerDue.map({ CalendarDay.parse($0) != nil }) ?? true else { return nil }
        let stamp = ns.substring(with: stampMatch.range(at: 1)).replacingOccurrences(of: "-", with: "") + "T"
            + (2...4).map { ns.substring(with: stampMatch.range(at: $0)) }.joined() + "Z"
        func event(_ kind: String, _ date: String, _ title: String) -> [String] {
            ["BEGIN:VEVENT", "UID:\(caseId)-\(kind)@delay-due", "DTSTAMP:\(stamp)",
             "DTSTART;VALUE=DATE:\(date.replacingOccurrences(of: "-", with: ""))", "SUMMARY:\(title)", "END:VEVENT"]
        }
        let lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Delay Due//Reminders//EN", "CALSCALE:GREGORIAN"]
            + event("claim-by", claimBy, "Claim by")
            + (answerDue.map { event("answer-due", $0, "Answer due") } ?? [])
            + ["END:VCALENDAR", ""]
        // All values are ASCII. Only a UID using a long case id can pass 75 octets.
        return lines.map { $0.utf8.count <= 75 ? $0 : String($0.prefix(75)) + "\r\n " + String($0.dropFirst(75)) }
            .joined(separator: "\r\n")
    }
}
