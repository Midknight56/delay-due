import Foundation
import Testing
@testable import DelayLogic

struct LetterTests {
    private let values = ["NAME": "Ada Renter", "BOOKING": "QXBRTM", "AMOUNT": "$700", "SECTION": "19(1)"]

    @Test func fillsOnlyTheVerdictAmountAndSection() {
        let draft = LetterDraft(subject: "Claim for {{BOOKING}}",
                                body: "I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}\n$900 and section 19(1)")
        let letter = fillLetter(draft, slots: values)
        #expect(letter.canExport)
        #expect(letter.subject == "Claim for QXBRTM")
        #expect(letter.body.contains("I request $700 under section 19(1).\nAda Renter"))
        #expect(!letter.body.contains("$900"))
        #expect(letter.body.components(separatedBy: "19(1)").count == 2)
    }

    @Test func namesEachMissingOrOmittedSlot() {
        let incomplete = fillLetter(nil, slots: ["NAME": " ", "BOOKING": nil])
        #expect(!incomplete.canExport)
        #expect(Set(incomplete.unfilledSlots) == ["NAME", "BOOKING", "AMOUNT", "SECTION"])
        let draft = LetterDraft(subject: "Claim for {{BOOKING}}", body: "{{NAME}} {{AMOUNT}}")
        #expect(fillLetter(draft, slots: values).unfilledSlots == ["SECTION"])
    }

    @Test func blocksExportWithMalformedSlotBraces() {
        let draft = LetterDraft(subject: "Claim for {{BOOKING}}",
                                body: "{{NAME}} requests {{AMOUNT}} under section {{SECTION}}. {EXTRA}")
        #expect(!fillLetter(draft, slots: values).canExport)
    }

    @Test func blocksExportWithBlankSubject() {
        let draft = LetterDraft(subject: "  ", body: "{{NAME}} {{BOOKING}} {{AMOUNT}} {{SECTION}}")
        #expect(!fillLetter(draft, slots: values).canExport)
    }
}
