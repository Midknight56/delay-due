import DelayLogic
import Foundation
import Testing

/// Every named case in shared/fixtures/logic/delay_due.json, as shared/logic/delay_due.test.ts replays them.
struct DelayDueFixtureTests {
    let pack: ApprPack

    init() throws {
        pack = try ApprPack(shared: Fixtures.shared)
    }

    @Test func eachGroupHasItsCases() throws {
        let counts = try ["delay", "amount", "claimBy", "answerDue", "quote", "compare", "letter", "ics"]
            .map { try Fixtures.cases($0).count }
        #expect(counts == [9, 67, 4, 4, 10, 3, 7, 3])
    }

    @Test func delay() throws {
        for item in try Fixtures.cases("delay") {
            let input = item["input"] as? [String] ?? []
            #expect(delayMinutes(sched: input[0], actual: input[1]) == item["expected"] as? Int, "\(item.text("name")!)")
        }
    }

    @Test func amount() throws {
        let defaults = try Fixtures.delayDue()["amountDefaults"] as? [String: Any] ?? [:]
        for item in try Fixtures.cases("amount") {
            let merged = defaults.merging(item.object("input") ?? [:]) { _, new in new }
            let input = try #require(AmountInput(
                minutes: merged["minutes"] as? Int,
                carrierSize: CarrierSize(rawValue: merged.text("carrierSize") ?? ""),
                toldDaysBefore: NoticeTiming(rawValue: merged.text("toldDaysBefore") ?? ""),
                chosenClass: merged.text("chosenClass"),
                choseRefund: merged["choseRefund"] as? Bool ?? false,
                incidentType: IncidentType(rawValue: merged.text("incidentType") ?? "")
            ), "\(item.text("name")!)")
            let expected = try #require(item.object("expected"))
            let want = AmountResult(amounts: expected["amounts"] as? [Int] ?? [], section: expected.text("section") ?? "",
                                    reason: expected.text("reason") ?? "")
            #expect(pack.amountFor(input) == want, "\(item.text("name")!)")
        }
    }

    @Test func claimBy() throws {
        for item in try Fixtures.cases("claimBy") {
            let want = item.object("expected").map { ClaimBy(date: $0.text("date")!, leapDayAdjusted: $0["leapDayAdjusted"] as! Bool) }
            #expect(pack.claimBy(item.text("input")!) == want, "\(item.text("name")!)")
        }
    }

    @Test func answerDue() throws {
        for item in try Fixtures.cases("answerDue") {
            #expect(pack.answerDue(item.object("input")!.text("receivedOn")!) == item.text("expected"), "\(item.text("name")!)")
        }
    }

    @Test func quote() throws {
        for item in try Fixtures.cases("quote") {
            let input = item.object("input")!
            let read = input.object("read")!
            let expected = item.object("expected")!
            let want: ReadCheck = expected["ok"] as? Bool == true ? .ok : .failed(expected.text("reason")!)
            #expect(pack.checkRead(readClass: read.text("class"), quote: read.text("quote"), noticeText: input.text("noticeText")!) == want,
                    "\(item.text("name")!)")
        }
    }

    @Test func compare() throws {
        func read(_ object: [String: Any]?) -> Read? { object.map { Read(readClass: $0.text("class")!, quote: $0.text("quote")!) } }
        for item in try Fixtures.cases("compare") {
            let input = item.object("input")!
            let expected = item.object("expected")!
            let want: ReadComparison = switch expected.text("status") {
            case "agree": .agree(read(expected.object("read"))!)
            case "differ": .differ(device: read(expected.object("device"))!, cloud: read(expected.object("cloud"))!)
            default: .pending(read(expected.object("read"))!, message: expected.text("message")!)
            }
            let result = compareReads(device: read(input.object("device"))!, cloud: read(input.object("cloud")))
            #expect(result == want, "\(item.text("name")!)")
            #expect(result.needsPick == (expected["needsPick"] as? Bool), "\(item.text("name")!)")
        }
    }

    @Test func letter() throws {
        for item in try Fixtures.cases("letter") {
            let input = item.object("input")!
            let draft = input.object("draft").map { LetterDraft(subject: $0.text("subject")!, body: $0.text("body")!) }
            let slots = (input.object("slots") ?? [:]).mapValues { $0 as? String }
            let expected = item.object("expected")!
            let want = FilledLetter(subject: expected.text("subject")!, body: expected.text("body")!,
                                    unfilledSlots: expected["unfilledSlots"] as! [String], canExport: expected["canExport"] as! Bool)
            #expect(fillLetter(draft, slots: slots) == want, "\(item.text("name")!)")
        }
    }

    @Test func calendar() throws {
        for item in try Fixtures.cases("ics") {
            let input = item.object("input")!
            let file = pack.remindersIcs(caseId: input.text("caseId")!, claimBy: input.text("claimBy")!,
                                         answerDue: input.text("answerDue"), generatedAt: input.text("generatedAt")!)
            #expect(file == item.text("expected"), "\(item.text("name")!)")
        }
    }

    @Test func calendarKeepsEventIdsWhenTheDatesAndTimeChange() throws {
        func ids(_ file: String?) -> [String] { (file ?? "").components(separatedBy: "\r\n").filter { $0.hasPrefix("UID:") } }
        let first = pack.remindersIcs(caseId: "case-123", claimBy: "2027-11-22", answerDue: "2027-01-20", generatedAt: "2026-11-23T13:00:00Z")
        let later = pack.remindersIcs(caseId: "case-123", claimBy: "2027-11-22", answerDue: "2027-01-21", generatedAt: "2026-11-24T13:00:00Z")
        #expect(ids(first) == ["UID:case-123-claim-by@delay-due", "UID:case-123-answer-due@delay-due"])
        #expect(ids(later) == ids(first))
    }

    @Test func thePackGivesThePromptExamplesAndItsSources() {
        #expect(pack.controlExamples == "A crew scheduling error; A delay caused by scheduled maintenance")
        #expect(pack.rules.count == 12)
        #expect(pack.rules.allSatisfy { !$0.section.isEmpty && $0.source.hasPrefix("https://") && !$0.readDate.isEmpty })
    }
}
