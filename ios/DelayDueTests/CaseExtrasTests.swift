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
}
