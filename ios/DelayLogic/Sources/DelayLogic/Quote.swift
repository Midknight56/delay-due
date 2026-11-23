import Foundation

private let whitespace = try! NSRegularExpression(pattern: #"[\p{White_Space}]+"#)

/// Curly quotes as straight ones, runs of Unicode white space as one space, outer spaces trimmed; case and other
/// punctuation stay.
func normalizeQuote(_ text: String) -> String {
    let straight = text.replacingOccurrences(of: "\u{2018}", with: "'").replacingOccurrences(of: "\u{2019}", with: "'")
        .replacingOccurrences(of: "\u{201C}", with: "\"").replacingOccurrences(of: "\u{201D}", with: "\"")
    let spaced = whitespace.stringByReplacingMatches(in: straight, range: NSRange(straight.startIndex..., in: straight), withTemplate: " ")
    return String(spaced.drop { $0 == " " }.reversed().drop { $0 == " " }.reversed())
}

extension ApprPack {
    /// A reader's answer passes when its class is in the enum and its quote is the airline's own words. A nil quote is
    /// one that was not text.
    public func checkRead(readClass: String?, quote: String?, noticeText: String) -> ReadCheck {
        guard let readClass, reasonClasses.contains(readClass) else { return .failed("Unknown reason class.") }
        guard let quote else { return .failed("The quote must be text.") }
        if readClass == "not_stated" {
            return quote.isEmpty ? .ok : .failed("A not_stated read must have an empty quote.")
        }
        let wanted = normalizeQuote(quote)
        if wanted.isEmpty { return .failed("A stated reason needs a quote.") }
        return normalizeQuote(noticeText).contains(wanted) ? .ok : .failed("The quote was not found in the notice.")
    }
}
