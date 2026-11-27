import DelayLogic
import Foundation
import HybridKit
import HybridKitTesting
import Testing
import UIKit
@testable import DelayDue

@MainActor
struct CaseExtrasTests {
  @Test func evidenceUsesTheCasePathAndKeepsPhotoBytesPrivate() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    let other = try #require(rig.app.newCase())
    #expect(!rig.app.addEvidence(id, day: "2026-02-30", note: "Gate closed"))
    #expect(!rig.app.addEvidence(id, day: "2026-11-22", note: "  "))
    #expect(rig.app.addEvidence(id, day: "2026-11-20", note: " Gate closed "))
    let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).pngData { context in
      context.cgContext.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    #expect(rig.app.addEvidence(id, day: "2026-11-22", note: "", photo: image))
    let rows = rig.app.evidence(id)
    #expect(rows.map(\.text) == ["", "Gate closed"])
    #expect(rig.app.evidence(other).isEmpty)
    let photo = try #require(rows.first)
    let kind = "cases/\(id)/events"
    let stored = try #require(rig.app.store.records["\(kind)/\(photo.id)"])
    #expect(stored["at"] == .string("2026-11-22T00:00:00.000Z"))
    #expect(rig.app.cloudShape(kind: kind, stored)["photo_local_id"] == nil)
    #expect(rig.app.evidencePhoto(photo) == image)
    let note = try #require(rows.last)
    let noteRecord = try #require(rig.app.store.records["\(kind)/\(note.id)"])
    #expect(rig.app.cloudShape(kind: kind, noteRecord)["text"] == .string("Gate closed"))
  }

  @Test func modelFailureCodesStayOutOfWorkspaceAndCalendarExports() async throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    #expect(rig.app.saveFlight(id, CaseReadsTests.letterFlight()) == nil)
    #expect(rig.app.chooseClass(id, "control"))
    for failure in [FailureKind.rateLimited, .serverBusy] {
      var job = CloudJob(id: Dates.newId(), kind: AppModel.secondReader, feature: AppModel.secondReader,
                         payload: "{}", deviceId: rig.app.prefs.deviceId, now: .now)
      job.status = .failed
      job.lastError = failure
      try await rig.app.jobStore.save(job)
    }
    await rig.app.refreshJobs()
    #expect(Set(rig.app.jobs.compactMap(\.lastError)) == [.rateLimited, .serverBusy])
    let archive = try #require(rig.app.makeArchive())
    let workspace = try String(contentsOf: archive, encoding: .utf8)
    let record = try #require(rig.app.caseRow(id))
    let calendar = try #require(rig.app.reminderCalendar(record))
    for failure in FailureKind.allCases {
      #expect(!workspace.contains("\"\(failure.rawValue)\""))
      #expect(!calendar.contains(failure.rawValue))
    }
  }

  @Test func reminderEditsFollowReceiptAndKeepTheOtherCaseFields() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    #expect(!rig.app.saveReminder(id, .sent, day: "2026-11-22"))
    #expect(rig.app.saveFlight(id, CaseReadsTests.flight()) == nil)
    #expect(rig.app.saveReminder(id, .sent, day: "2026-11-22"))
    #expect(!rig.app.saveReminder(id, .received, day: "2026-11-21"))
    #expect(rig.app.saveReminder(id, .received, day: "2026-11-24"))
    #expect(!rig.app.saveReminder(id, .answered, day: "2026-11-23"))
    #expect(rig.app.saveReminder(id, .answered, day: "2026-11-24"))
    let stored = try #require(rig.app.store.records["cases/\(id)"])
    #expect(stored["state"] == .string("answered"))
    #expect(stored["revision"] == .number(5))
    #expect(stored["flight_no"] == .string("ZZ123"))
  }

  @Test func onlyTheSentDateAndCaseStateReachSync() async throws {
    let wire = SyncWire()
    defer { wire.fixture.cleanUp() }
    let id = try #require(wire.app.newCase())
    #expect(wire.app.saveFlight(id, CaseReadsTests.letterFlight()) == nil)
    #expect(wire.app.chooseClass(id, "control"))
    let row = try #require(wire.app.caseRow(id))
    let draft = LetterDraft(subject: "Claim for {{BOOKING}}",
                            body: "I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}")
    let letter = fillCaseLetter(row, draft)
    #expect(letter.canExport)
    #expect(wire.app.saveReminder(id, .sent, day: "2026-11-24"))
    await wire.app.syncAccount()
    let path = "\(SyncWire.workspacePath)/cases/\(id)"
    let write = try #require(wire.account.ops.last { $0.path == path }?.data)
    #expect(write["sent_on"] == .string("2026-11-24"))
    #expect(write["received_on"] == .string("2026-11-24"))
    #expect(write["state"] == .string("sent"))
    #expect(write["booking_ref"] == nil && write["passenger_names"] == nil)
    for local in ["Ada Renter", "QXBRTM", "Claim for", "I request"] {
      #expect(!write.serialized().contains(local))
    }
    let saved = try #require(wire.app.caseRow(id))
    #expect(saved.sentOn == "2026-11-24" && saved.state == "sent")
    #expect(wire.app.reminderCalendar(saved)?.contains("DTSTART;VALUE=DATE:20271122") == true)
  }

  @Test func theShortLetterBlocksExportUntilTheCaseSlotsAreFilled() throws {
    let rig = Rig(online: false)
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    var form = CaseReadsTests.letterFlight()
    form.booking = ""
    #expect(rig.app.saveFlight(id, form) == nil)
    let row = try #require(rig.app.caseRow(id))
    let letter = fillCaseLetter(row, nil)
    #expect(!letter.canExport)
    #expect(Set(letter.unfilledSlots) == ["BOOKING", "AMOUNT", "SECTION"])
  }

  @Test func tariffQueuesTheReviewedTextAndSavesOnlyGroundedCards() async throws {
    let answer = #"{"cards":[{"topic":"Bags","quote":"Two bags","page":null},{"topic":"Meals","quote":"Hot meals","page":null}]}"#
    let rig = Rig(steps: [.answer(answer, source: .inCloud)], online: false)
    defer { rig.fixture.cleanUp() }
    CaseReadsTests().enableCloud(rig.app)
    await rig.app.registerTariffJobs()
    let file = TariffFile(text: "Two bags", sourceName: "Tariff.txt", paged: false)
    let review = try #require(rig.app.tariffReview(file))
    #expect(review.request.text.contains("Two bags"))
    #expect(await !rig.app.queueTariff(review))
    #expect(rig.app.recordTariffSend(review))
    #expect(await rig.app.queueTariff(review))
    #expect(rig.app.tariffCards.isEmpty)
    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(rig.app.tariffCards.map(\.quote) == ["Two bags"])
    #expect(rig.app.tariffCards.first?.sourceName == "Tariff.txt")
    #expect(rig.app.tariffResult?.dropped == 1)
  }

  /// Why ticks the rules the verdict uses. The amount names 19(1), but the words that pay it are one tier under it.
  @Test func whyTicksTheTierThatPaysTheAmount() throws {
    let rig = Rig()
    let id = try #require(rig.app.newCase())
    #expect(rig.app.saveFlight(id, CaseReadsTests.letterFlight()) == nil)
    #expect(rig.app.chooseClass(id, "control"))
    let verdict = CaseTables.pack.caseVerdict(try #require(rig.app.caseRow(id)).facts)
    let amount = try #require(verdict.amount?.amounts.first)
    let used = VerdictWords.usedRules(verdict)
    let tiers = ["large_first_tier", "large_second_tier", "large_third_tier"].filter(used.contains)
    #expect(tiers.count == 1)
    let tier = try #require(CaseTables.pack.rules.first { $0.id == tiers.first })
    #expect(tier.quotes.first?.hasPrefix(VerdictWords.money(amount)) == true)
    #expect(used.isSuperset(of: ["control_only", "claim_limit"]))
  }

  @Test func whyShowsSectionOneTwoQuoteAsTwoLines() throws {
    let rule = try #require(CaseTables.pack.rules.first { $0.section == "1(2)" })
    let lines = rule.quotes.joined(separator: "\n").split(separator: "\n", omittingEmptySubsequences: false)
    try #require(lines.count == 2)
    #expect(lines[0].hasSuffix("calendar years"))
    #expect(lines[1].hasPrefix("small carrier"))
  }
}
