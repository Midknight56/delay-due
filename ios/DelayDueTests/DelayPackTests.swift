import DelayLogic
import Foundation
import Testing

/// The app bundles shared/ whole, so the rule pack and the domain enums load from inside the app.
@MainActor
struct DelayPackTests {
  @Test func theBundledPackGivesTheHappyJourneyAmount() throws {
    let pack = try ApprPack(shared: Rig.sharedURL)
    let input = try #require(AmountInput(minutes: 380, carrierSize: .large, toldDaysBefore: .within14, chosenClass: "control",
                                         choseRefund: false, incidentType: .delay))
    #expect(pack.amountFor(input) == AmountResult(amounts: [700], section: "19(1)", reason: "Minimum compensation."))
    #expect(pack.claimBy("2026-11-23") == ClaimBy(date: "2027-11-22", leapDayAdjusted: false))
    #expect(pack.currency == "CAD")
  }
}
