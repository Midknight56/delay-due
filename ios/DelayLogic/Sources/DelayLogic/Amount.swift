import Foundation

extension ApprPack {
    /// The amounts in CAD (large first when the carrier size is unsure), the section and the reason line. A refund
    /// with no new flight has no arrival: pass nil minutes.
    public func amountFor(_ input: AmountInput) -> AmountResult {
        let tiers = input.carrierSize == .small ? smallTiers : largeTiers
        let tooShort = input.minutes.map { $0 < tiers[0].minimum_minutes } ?? !input.choseRefund
        if input.chosenClass != eligibleClass || input.toldDaysBefore == .over14 || tooShort {
            return AmountResult(amounts: [], section: compensationArticle, reason: "No amount under section \(compensationArticle)")
        }
        let sizes: [CarrierSize] = input.carrierSize == .unsure ? [.large, .small] : [input.carrierSize]
        let minutes = input.minutes ?? tiers[0].minimum_minutes
        let amounts = sizes.map { size in
            input.choseRefund
                ? (size == .large ? refund.large : refund.small)
                : (size == .large ? largeTiers : smallTiers).last { minutes >= $0.minimum_minutes }!.amount
        }
        let notice = input.incidentType == .cancellation ? cancellationNotice : delayNotice
        var reason = input.incidentType == .cancellation ? "Cancellation under section \(notice.section)." : "Minimum compensation."
        if input.toldDaysBefore == .unsure {
            reason += "\nonly if you were told \(notice.maxDays) days or less before"
        }
        return AmountResult(amounts: amounts, section: input.choseRefund ? refund.section : arrivalSection, reason: reason)
    }
}
