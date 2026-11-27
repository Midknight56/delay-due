import Foundation

private let requiredSlots = ["NAME", "BOOKING", "AMOUNT", "SECTION"]

/// The letter used with no signal, and when the model's letter cannot be used.
public let builtInLetter = LetterDraft(
    subject: "Compensation request for booking {{BOOKING}}",
    body: "Hello,\n\nI am requesting {{AMOUNT}} in compensation under section {{SECTION}} of the Air Passenger Protection Regulations for the disruption to booking {{BOOKING}}.\n\nThank you,\n{{NAME}}"
)

private let slot = #"\{\{([^{}\r\n]*)\}\}"#
private let money = #"(?:\b(?:CAD|USD|CA|US)[ \t]*)?\$[ \t]*(?:\d+(?:[,   ]\d{3})*(?:[.,]\d+)?|[.,]\d+)(?:[ \t]*(?:CAD|USD)\b)?"#
private let sectionNumber = #"\d+(?:\.\d+)*(?:[ \t]*\([a-z0-9]+\))*"#
private let sectionJoin = #"(?:[ \t]*,[ \t]*(?:(?:and|or)[ \t]+)?|[ \t]+(?:and|or|to)[ \t]+|[ \t]*[-–][ \t]*)"#
private let sectionLabel = #"(?<![a-z0-9_])(?:subparagraphs?|paragraphs?|subsections?|sections?|ss?\.|§{1,2})[ \t\r\n  ]*"#
private let bareSection = #"(?<![a-z0-9_])\d+(?:\.\d+)*(?:[ \t]*\([a-z0-9]+\))+(?![a-z0-9_])"#
private let labeledSection = sectionLabel + sectionNumber + "(?:" + sectionJoin + sectionNumber + ")*"
private let slotRegex = try! NSRegularExpression(pattern: slot)
private let draftParts = try! NSRegularExpression(pattern: [slot, money, labeledSection, bareSection].joined(separator: "|"),
                                                  options: [.caseInsensitive])
private let doubleSpaces = try! NSRegularExpression(pattern: #"[ \t]{2,}"#)
private let leadingPunctuation = try! NSRegularExpression(pattern: #"^[ \t]*[.,:;]+[ \t]*"#, options: [.anchorsMatchLines])
private let repeatedStops = try! NSRegularExpression(pattern: #"([.!?])(?:[ \t]*[.!?])+(?=[ \t]*\r?$)"#, options: [.anchorsMatchLines])
private let wordDash = try! NSRegularExpression(pattern: #"\p{L}\s*[\u2010-\u2015-]\s*\p{L}"#)

extension LetterDraft {
    public var hasSlots: Bool { subject.contains("{") || subject.contains("}") || body.contains("{") || body.contains("}") }

    public var canExport: Bool {
        !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasSlots
    }

    public var isUsableTemplate: Bool { usableTemplate != nil }

    public var usableTemplateText: String? { usableTemplate.map { $0.subject + "\n" + $0.body } }

    /// The filled subject and body for validation before real booking details are inserted.
    public var usableTemplate: FilledLetter? {
        let filled = fillLetter(self, slots: Dictionary(uniqueKeysWithValues: requiredSlots.map { ($0, $0) }))
        let text = filled.subject + "\n" + filled.body
        guard filled.canExport, wordDash.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) == nil else {
            return nil
        }
        return filled
    }
}

private func replacing(_ regex: NSRegularExpression, in text: String, with template: String) -> String {
    regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
}

/// Takes out any amount and section number the model wrote, keeping the slots, so only code puts them in.
private func stripDraftClaims(_ text: String) -> String {
    let ns = text as NSString
    var stripped = ""
    var last = 0
    for match in draftParts.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
        stripped += ns.substring(with: NSRange(location: last, length: match.range.location - last))
        let part = ns.substring(with: match.range)
        if part.hasPrefix("{{") { stripped += part }
        last = NSMaxRange(match.range)
    }
    stripped += ns.substring(from: last)
    if stripped == text { return stripped }
    stripped = replacing(doubleSpaces, in: stripped, with: " ")
    stripped = replacing(leadingPunctuation, in: stripped, with: "")
    stripped = replacing(repeatedStops, in: stripped, with: "$1")
    return stripped.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Fills the four slots with values from code on the device. Any slot left open, missing or unknown blocks export.
public func fillLetter(_ draft: LetterDraft?, slots values: [String: String?]) -> FilledLetter {
    let template = draft ?? builtInLetter
    var seen: Set<String> = []
    var unfilled: [String] = []
    func note(_ name: String) { if !unfilled.contains(name) { unfilled.append(name) } }
    func fill(_ text: String) -> String {
        let source = stripDraftClaims(text)
        let ns = source as NSString
        var out = ""
        var last = 0
        for match in slotRegex.matches(in: source, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: match.range.location - last))
            let name = ns.substring(with: match.range(at: 1))
            if requiredSlots.contains(name) {
                seen.insert(name)
                if let value = values[name] ?? nil, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    out += value
                    last = NSMaxRange(match.range)
                    continue
                }
            }
            note(name)
            out += ns.substring(with: match.range)
            last = NSMaxRange(match.range)
        }
        return out + ns.substring(from: last)
    }
    let subject = fill(template.subject)
    let body = fill(template.body)
    for name in requiredSlots where !seen.contains(name) { note(name) }
    for text in [subject, body] {
        let ns = text as NSString
        for match in slotRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) { note(ns.substring(with: match.range(at: 1))) }
    }
    return FilledLetter(subject: subject, body: body, unfilledSlots: unfilled,
                        canExport: unfilled.isEmpty && LetterDraft(subject: subject, body: body).canExport)
}
