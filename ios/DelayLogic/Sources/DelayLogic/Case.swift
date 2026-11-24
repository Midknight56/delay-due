import Foundation

/// The case fields the verdict reads (shared/schemas/case.schema.json). Blank draft fields are nil.
public struct CaseFacts: Sendable, Equatable {
    public var flightNo: String?
    public var incidentDate: String?
    public var schedArrival: String?
    public var actualArrival: String?
    public var incidentType: IncidentType
    public var carrierSize: CarrierSize
    public var toldDaysBefore: NoticeTiming
    public var choseRefund: Bool
    public var deviceRead: Read?
    public var cloudRead: Read?
    public var chosenClass: String?

    public init(flightNo: String?, incidentDate: String?, schedArrival: String?, actualArrival: String?,
                incidentType: IncidentType, carrierSize: CarrierSize, toldDaysBefore: NoticeTiming, choseRefund: Bool,
                deviceRead: Read?, cloudRead: Read?, chosenClass: String?) {
        self.flightNo = flightNo
        self.incidentDate = incidentDate
        self.schedArrival = schedArrival
        self.actualArrival = actualArrival
        self.incidentType = incidentType
        self.carrierSize = carrierSize
        self.toldDaysBefore = toldDaysBefore
        self.choseRefund = choseRefund
        self.deviceRead = deviceRead
        self.cloudRead = cloudRead
        self.chosenClass = chosenClass
    }
}

public struct CaseVerdict: Sendable, Equatable {
    public var minutes: Int?
    public var deadline: ClaimBy?
    public var comparison: ReadComparison?
    public var reason: String?
    public var read: Read?
    public var amount: AmountResult?
}

/// The flight fields still blank, in the case schema's order. A cancellation needs no actual arrival.
public func missingVerdictFields(_ facts: CaseFacts) -> [String] {
    let fields: [(String, String?)] = [("flight_no", facts.flightNo), ("incident_date", facts.incidentDate),
                                       ("sched_arrival", facts.schedArrival), ("actual_arrival", facts.actualArrival)]
    return fields.filter { name, value in
        value == nil && (name != "actual_arrival" || facts.incidentType != .cancellation)
    }.map(\.0)
}

extension ApprPack {
    public func caseVerdict(_ facts: CaseFacts) -> CaseVerdict {
        var verdict = CaseVerdict()
        if let sched = facts.schedArrival, let actual = facts.actualArrival {
            verdict.minutes = delayMinutes(sched: sched, actual: actual)
        }
        verdict.deadline = facts.incidentDate.flatMap(claimBy)
        verdict.comparison = facts.deviceRead.map { compareReads(device: $0, cloud: facts.cloudRead) }
        let differ = verdict.comparison?.needsPick == true
        verdict.reason = facts.chosenClass ?? (differ ? nil : (facts.deviceRead ?? facts.cloudRead)?.readClass)
        verdict.read = [facts.deviceRead, facts.cloudRead].compactMap { $0 }.first { $0.readClass == verdict.reason }
        let ready = missingVerdictFields(facts).isEmpty && (verdict.minutes != nil || facts.actualArrival == nil)
        if let reason = verdict.reason, ready,
           let input = AmountInput(minutes: verdict.minutes, carrierSize: facts.carrierSize,
                                   toldDaysBefore: facts.toldDaysBefore, chosenClass: reason,
                                   choseRefund: facts.choseRefund, incidentType: facts.incidentType) {
            verdict.amount = amountFor(input)
        }
        return verdict
    }

    /// Whole days from today to the claim date, or nil while the incident date is blank.
    public func daysLeft(incidentDate: String?, today: String) -> Int? {
        guard let deadline = incidentDate.flatMap(claimBy).flatMap({ CalendarDay.parse($0.date) }),
              let now = CalendarDay.parse(today) else { return nil }
        return deadline.number - now.number
    }
}

/// One entry of shared/tables/personal_codes.json: a code pattern and the matches it lets through.
public struct PersonalCode: Sendable {
    public var name: String
    public var pattern: String
    public var allow: [String]

    public init(name: String, pattern: String, allow: [String]) {
        self.name = name
        self.pattern = pattern
        self.allow = allow
    }

    /// shared/tables/caps_words.json: the common capital words a 6 letter word in capitals may be without being a code.
    public static func capsWords(shared: URL) throws -> Set<String> {
        let data = try Data(contentsOf: shared.appending(path: "tables/caps_words.json"))
        return Set(try JSONDecoder().decode([String].self, from: data))
    }

    public static func load(shared: URL) throws -> [PersonalCode] {
        let data = try Data(contentsOf: shared.appending(path: "tables/personal_codes.json"))
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let name = row["name"] as? String, let pattern = row["pattern"] as? String else { return nil }
            return PersonalCode(name: name, pattern: pattern, allow: row["allow"] as? [String] ?? [])
        }
    }
}

/// The notice with every personal line removed (web `scrubNotice`): booking values and names, emails and phones,
/// labelled booking or name lines, greetings, a line that is only a name, a 6 letter word in capitals that is not a
/// common capital word, and any code the table names.
public func scrubNotice(_ text: String, bookingRef: String?, names: [String], codes: [PersonalCode],
                        capsWords: Set<String>) -> String {
    let values = ([bookingRef ?? ""] + names).map(Scrub.normalize).filter { !$0.isEmpty }
    let words = values.flatMap { $0.split(separator: " ").map(String.init).filter { $0.count >= 2 } }
    let deny = (values + words).map { $0.lowercased() }
    let rules = codes.compactMap { code -> (NSRegularExpression, [NSRegularExpression])? in
        guard let pattern = try? NSRegularExpression(pattern: code.pattern) else { return nil }
        // An allow entry must match the whole code, as in the kit's send scan, never a part of it.
        return (pattern, code.allow.compactMap { try? NSRegularExpression(pattern: "^(?:\($0))$") })
    }
    let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
        .split(omittingEmptySubsequences: false) { "\n\r\u{85}\u{2028}\u{2029}".contains($0) }
    let kept = lines.map(String.init).filter { line in
        let scan = Scrub.normalize(line)
        let lower = scan.lowercased()
        if deny.contains(where: { lower.contains($0) }) { return false }
        if [Scrub.email, Scrub.phone, Scrub.label, Scrub.nameLine].contains(where: { Scrub.hits($0, scan) }) {
            return false
        }
        // The code table matches without case, so it lets every 6 letter word pass. A booking code can be 6 capital
        // letters, so a 6 letter word in capitals counts as a code unless it is a common capital word.
        if Scrub.matches(Scrub.capsCode, scan).contains(where: { !capsWords.contains($0) }) { return false }
        return !rules.contains { pattern, allow in
            Scrub.matches(pattern, scan).contains { value in !allow.contains { Scrub.hits($0, value) } }
        }
    }
    return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
}

/// The web's line rules (web/src/data/cases.ts and shared/logic/personalScan.ts), as ICU patterns.
enum Scrub {
    static let email = regex(#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
    static let phone = regex(#"\+?\d(?:[\s.()-]*\d){9,}"#)
    static let label = regex(#"\b(?:booking|reservation|confirmation)\s*(?:ref(?:erence)?|code|number|id|#)|\b(?:passenger(?:\s+names?)?\s*[:#-]|(?:travell?er|full|given|first|last)\s+name\b|name\s*:|PNR\b)|^\s*(?:dear|hello|hi|greetings|attention|attn)\b"#, [.caseInsensitive])
    static let capsCode = regex(#"\b[A-Z]{6}\b"#)
    static let nameLine = regex(#"^\p{Lu}[\p{Ll}'’-]+(?: +\p{Lu}[\p{Ll}'’-]+)+(?:[,.])?$"#)

    static func regex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    static func normalize(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func hits(_ pattern: NSRegularExpression, _ text: String) -> Bool {
        pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    static func matches(_ pattern: NSRegularExpression, _ text: String) -> [String] {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }
}
