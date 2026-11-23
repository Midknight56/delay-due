import Foundation

/// The Canada rule pack (`rules/ca-appr.json`) and the domain enums it is checked with, read from the app's shared
/// folder. Plain code owns every amount and date: the values come from these rows, never from a model.
public struct ApprPack: Sendable {
    public struct Rule: Sendable, Equatable {
        public let id: String
        public let section: String
        /// The official words, one entry per quoted passage.
        public let quotes: [String]
        public let source: String
        public let readDate: String
    }

    public struct ReasonClass: Sendable, Equatable {
        public let id: String
        public let definition: String
        public let section: String
    }

    struct Tier: Decodable, Sendable {
        let minimum_minutes: Int
        let amount: Int
    }

    public let id: String
    public let name: String
    public let version: String
    public let currency: String
    public let compensationArticle: String
    /// control, safety and outside with their definitions and sections, in that order.
    public let classes: [ReasonClass]
    /// Each prompt example list, its entries' text joined with "; ".
    public let controlExamples: String
    public let safetyExamples: String
    public let outsideExamples: String
    public let rules: [Rule]

    let largeTiers: [Tier]
    let smallTiers: [Tier]
    let refund: (section: String, large: Int, small: Int)
    let delayNotice: (section: String, maxDays: Int)
    let cancellationNotice: (section: String, maxDays: Int)
    let eligibleClass: String
    let arrivalSection: String
    let claimYears: Int
    let claimDaysBefore: Int
    let answerDays: Int
    let reasonClasses: Set<String>
    let recordId: NSRegularExpression

    public init(shared: URL) throws {
        let pack = try Self.object(Data(contentsOf: shared.appending(path: "rules/ca-appr.json")))
        let enums = try Self.object(Data(contentsOf: shared.appending(path: "schemas/domain_enums.json")))
        let rows = try Self.list(pack["rules"])
        func row(_ id: String) throws -> [String: Any] {
            guard let found = rows.first(where: { $0["id"] as? String == id }) else { throw Problem("Missing APPR rule: \(id)") }
            return found
        }
        func value<Value: Decodable>(_ id: String, as type: Value.Type = Value.self) throws -> Value {
            try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: try row(id)["value"] ?? NSNull(), options: .fragmentsAllowed))
        }
        func section(_ id: String) throws -> String { try Self.text(try row(id)["section"]) }

        id = try Self.text(pack["id"])
        name = try Self.text(pack["name"])
        version = try Self.text(pack["version"])
        currency = try Self.text(pack["currency"])
        compensationArticle = try Self.text(pack["compensation_article"])
        let classTable = pack["classes"] as? [String: [String: Any]] ?? [:]
        classes = try ["control", "safety", "outside"].map { key in
            guard let entry = classTable[key] else { throw Problem("Missing class: \(key)") }
            return ReasonClass(id: key, definition: try Self.text(entry["definition"]), section: try Self.text(entry["section"]))
        }
        func examples(_ key: String) throws -> String {
            try Self.list(pack[key]).map { try Self.text($0["text"]) }.joined(separator: "; ")
        }
        controlExamples = try examples("control_examples")
        safetyExamples = try examples("safety_examples")
        outsideExamples = try examples("outside_examples")
        rules = try rows.map {
            Rule(id: try Self.text($0["id"]), section: try Self.text($0["section"]), quotes: try Self.texts($0["quote"]),
                 source: try Self.text($0["source"]), readDate: try Self.text($0["read_date"]))
        }

        largeTiers = try ["large_first_tier", "large_second_tier", "large_third_tier"].map { try value($0, as: Tier.self) }
        smallTiers = try value("small_tiers")
        let refunds: [String: Int] = try value("refund")
        guard let large = refunds["large"], let small = refunds["small"] else { throw Problem("Refund needs large and small") }
        refund = (try section("refund"), large, small)
        struct Notice: Decodable { let max_days: Int }
        delayNotice = (try section("delay_notice"), try value("delay_notice", as: Notice.self).max_days)
        cancellationNotice = (try section("cancellation_notice"), try value("cancellation_notice", as: Notice.self).max_days)
        struct Eligibility: Decodable { let eligible_class: String }
        eligibleClass = try value("control_only", as: Eligibility.self).eligible_class
        arrivalSection = try section("original_ticket_arrival")
        struct ClaimLimit: Decodable { let anniversary_years: Int; let days_before: Int }
        let limit = try value("claim_limit", as: ClaimLimit.self)
        claimYears = limit.anniversary_years
        claimDaysBefore = limit.days_before
        struct AnswerLimit: Decodable { let days_after_receipt: Int }
        answerDays = try value("answer_limit", as: AnswerLimit.self).days_after_receipt
        guard largeTiers.first != nil, smallTiers.first != nil else { throw Problem("Missing compensation tiers") }

        let defs = enums["$defs"] as? [String: [String: Any]] ?? [:]
        reasonClasses = Set(defs["reason_class"]?["enum"] as? [String] ?? [])
        recordId = try NSRegularExpression(pattern: try Self.text(defs["record_id"]?["pattern"]))
    }

    struct Problem: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private static func object(_ data: Data) throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("Not a JSON object") }
        return value
    }

    private static func list(_ value: Any?) throws -> [[String: Any]] {
        guard let rows = value as? [[String: Any]] else { throw Problem("Not a JSON list") }
        return rows
    }

    private static func texts(_ value: Any?) throws -> [String] {
        if let one = value as? String { return [one] }
        guard let many = value as? [String], !many.isEmpty else { throw Problem("Missing text") }
        return many
    }

    private static func text(_ value: Any?) throws -> String {
        guard let text = value as? String else { throw Problem("Missing text") }
        return text
    }
}
