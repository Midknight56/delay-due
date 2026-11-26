import Foundation
import Testing
@testable import DelayLogic

/// The web's case review rules (web/tests/unit/case-review.test.ts): blank draft fields stay out of the math, the
/// 6 h 20 min case pays $700 with its claim date, differing readers need a choice, and personal lines leave the notice.
struct CaseReviewTests {
    let pack = try! ApprPack(shared: Fixtures.shared)
    static let quote = "Crew scheduling error"
    static let flight = CaseFacts(
        flightNo: "ZZ123", incidentDate: "2026-11-23",
        schedArrival: "2026-11-23T11:00:00-05:00", actualArrival: "2026-11-23T17:20:00-05:00",
        incidentType: .delay, carrierSize: .large, toldDaysBefore: .within14, choseRefund: false,
        deviceRead: Read(readClass: "control", quote: quote), cloudRead: nil, chosenClass: nil)

    @Test func blankDraftFieldsStayOutOfTheArrivalMathAndTheClaimDate() {
        let draft = CaseFacts(flightNo: nil, incidentDate: nil, schedArrival: nil, actualArrival: nil,
                              incidentType: .delay, carrierSize: .unsure, toldDaysBefore: .unsure, choseRefund: false,
                              deviceRead: nil, cloudRead: nil, chosenClass: nil)
        let verdict = pack.caseVerdict(draft)
        #expect(verdict.minutes == nil && verdict.deadline == nil && verdict.amount == nil)
        #expect(missingVerdictFields(draft) == ["flight_no", "incident_date", "sched_arrival", "actual_arrival"])
    }

    @Test func noAmountWhileTheFlightNumberOrDateIsMissing() {
        var noNumber = Self.flight
        noNumber.flightNo = nil
        var noDate = Self.flight
        noDate.incidentDate = nil
        #expect(pack.caseVerdict(noNumber).amount == nil)
        #expect(pack.caseVerdict(noDate).amount == nil)
    }

    @Test func aCancellationNeedsNoActualArrival() {
        var cancelled = Self.flight
        cancelled.incidentType = .cancellation
        cancelled.actualArrival = nil
        #expect(missingVerdictFields(cancelled).isEmpty)
        #expect(pack.caseVerdict(cancelled).amount != nil)
    }

    @Test func theSixHourTwentyCasePaysSevenHundredWithItsClaimDate() {
        let verdict = pack.caseVerdict(Self.flight)
        #expect(verdict.minutes == 380)
        #expect(verdict.amount?.amounts == [700])
        #expect(verdict.deadline?.date == "2027-11-22")
        #expect(verdict.reason == "control")
        #expect(verdict.read == Read(readClass: "control", quote: Self.quote))
    }

    @Test func differingReadersNeedAChoiceAndAgreeingOnesShowOneRead() {
        var agree = Self.flight
        agree.cloudRead = Read(readClass: "control", quote: Self.quote)
        #expect(pack.caseVerdict(agree).comparison == .agree(Read(readClass: "control", quote: Self.quote)))
        var differ = Self.flight
        differ.cloudRead = Read(readClass: "safety", quote: Self.quote)
        #expect(pack.caseVerdict(differ).comparison?.needsPick == true)
        #expect(pack.caseVerdict(differ).amount == nil)
        differ.chosenClass = "control"
        #expect(pack.caseVerdict(differ).amount?.amounts == [700])
    }

    @Test func daysLeftCountToTheClaimDate() {
        #expect(pack.daysLeft(incidentDate: "2026-11-23", today: "2026-11-23") == 364)
        #expect(pack.daysLeft(incidentDate: nil, today: "2026-11-23") == nil)
    }

    @Test func personalLinesLeaveTheNoticeBeforeEitherReader() throws {
        let codes = try PersonalCode.load(shared: Fixtures.shared)
        let caps = try PersonalCode.capsWords(shared: Fixtures.shared)
        let clean = scrubNotice("Sample Person\nQ4H7T2\nBooking code ABCDEF\n" + Self.quote,
                                bookingRef: "Q4H7T2", names: ["Sample Person"], codes: codes, capsWords: caps)
        #expect(clean == Self.quote)
        let kept = scrubNotice("Dear traveller,\nYour flight was late.\nCall +1 902 555 0100\nWeather at the airport",
                               bookingRef: nil, names: [], codes: codes, capsWords: caps)
        #expect(kept == "Your flight was late.\nWeather at the airport")
    }

    private func scrub(_ text: String, bookingRef: String? = "Q4H7T2", names: [String] = ["Mira Venn"]) throws -> String {
        let codes = try PersonalCode.load(shared: Fixtures.shared)
        let caps = try PersonalCode.capsWords(shared: Fixtures.shared)
        return scrubNotice(text, bookingRef: bookingRef, names: names, codes: codes, capsWords: caps)
    }

    @Test func oneLinePhotoCopyKeepsTheReasonAsItsOwnLine() throws {
        let clean = try scrub("Practice delay notice Mira Venn Q4H7T2 " + Self.quote)
        #expect(clean == "Practice delay notice\n" + Self.quote)
    }

    @Test func oneLineCutCoversSurnameFirstOtherCasesAndMarkOnlyPieces() throws {
        let surnameFirst = try scrub("Practice delay notice VENN, mira q4h7t2 " + Self.quote)
        #expect(surnameFirst == "Practice delay notice\n" + Self.quote)
        let marks = try scrub("Mira Venn - Q4H7T2 - " + Self.quote)
        #expect(marks == Self.quote)
    }

    @Test func nameWordsAreCutOnlyAtWordEnds() throws {
        let line = "Alpha weather system closed the runway"
        let clean = try scrub(line, bookingRef: nil, names: ["Al Bo"])
        #expect(clean == line)
        let embeddedCode = try scrub("Q4H7T2X " + Self.quote)
        #expect(embeddedCode == "")
    }

    @Test func oneLineWithOnlyTheCodeAndNameLeavesNoReason() throws {
        let notice = try scrub("Mira Venn Q4H7T2")
        #expect(notice == "")
        var flight = Self.flight
        flight.deviceRead = nil
        let verdict = pack.caseVerdict(flight)
        #expect(verdict.reason == nil)
        #expect(verdict.amount == nil)
    }
}
