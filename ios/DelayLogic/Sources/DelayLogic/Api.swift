import Foundation

public enum CarrierSize: String, Sendable { case large, small, unsure }
public enum NoticeTiming: String, Sendable { case over14 = "over_14", within14 = "14_or_less", unsure }
public enum IncidentType: String, Sendable { case delay, cancellation }

public struct AmountInput: Sendable {
    public var minutes: Int?
    public var carrierSize: CarrierSize
    public var toldDaysBefore: NoticeTiming
    public var chosenClass: String?
    public var choseRefund: Bool
    public var incidentType: IncidentType

    public init?(minutes: Int?, carrierSize: CarrierSize?, toldDaysBefore: NoticeTiming?, chosenClass: String?,
                 choseRefund: Bool, incidentType: IncidentType?) {
        guard let carrierSize, let toldDaysBefore, let incidentType else { return nil }
        self.minutes = minutes
        self.carrierSize = carrierSize
        self.toldDaysBefore = toldDaysBefore
        self.chosenClass = chosenClass
        self.choseRefund = choseRefund
        self.incidentType = incidentType
    }
}

public struct AmountResult: Sendable, Equatable {
    public var amounts: [Int]
    public var section: String
    public var reason: String

    public init(amounts: [Int], section: String, reason: String) {
        self.amounts = amounts
        self.section = section
        self.reason = reason
    }
}

public struct ClaimBy: Sendable, Equatable {
    public var date: String
    public var leapDayAdjusted: Bool

    public init(date: String, leapDayAdjusted: Bool) {
        self.date = date
        self.leapDayAdjusted = leapDayAdjusted
    }
}

public enum ReadCheck: Sendable, Equatable {
    case ok
    case failed(String)
}

/// One reader's answer: the reason class and the airline's own words for it.
public struct Read: Sendable, Equatable {
    public var readClass: String
    public var quote: String

    public init(readClass: String, quote: String) {
        self.readClass = readClass
        self.quote = quote
    }
}

public struct LetterDraft: Sendable, Equatable {
    public var subject: String
    public var body: String

    public init(subject: String, body: String) {
        self.subject = subject
        self.body = body
    }
}

public struct FilledLetter: Sendable, Equatable {
    public var subject: String
    public var body: String
    public var unfilledSlots: [String]
    public var canExport: Bool

    public init(subject: String, body: String, unfilledSlots: [String], canExport: Bool) {
        self.subject = subject
        self.body = body
        self.unfilledSlots = unfilledSlots
        self.canExport = canExport
    }
}
