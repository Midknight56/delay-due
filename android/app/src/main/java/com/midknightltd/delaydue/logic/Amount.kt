package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

data class AmountInput(
    val minutes: Long?,
    val carrierSize: String,
    val toldDaysBefore: String,
    val chosenClass: String?,
    val choseRefund: Boolean,
    val incidentType: String,
)

data class AmountResult(val amounts: List<Int>, val section: String, val reason: String)

private data class Tier(val minimumMinutes: Int, val amount: Int)

private fun tier(value: JsonElement): Tier {
    val row = value.jsonObject
    return Tier(row.getValue("minimum_minutes").jsonPrimitive.int, row.getValue("amount").jsonPrimitive.int)
}

fun amountFor(input: AmountInput): AmountResult {
    val (minutes, carrierSize, toldDaysBefore, chosenClass, choseRefund, incidentType) = input
    val article = ApprRules.compensationArticle
    val noAmount = AmountResult(emptyList(), article, "No amount under section $article")
    val eligibility = ApprRules.rule("control_only").value.jsonObject
    if (chosenClass != eligibility.getValue("eligible_class").jsonPrimitive.content || toldDaysBefore == "over_14") {
        return noAmount
    }

    val large = listOf("large_first_tier", "large_second_tier", "large_third_tier")
        .map { tier(ApprRules.rule(it).value) }
    val small = ApprRules.rule("small_tiers").value.jsonArray.map(::tier)
    val tiers = if (carrierSize == "small") small else large
    if (minutes == null && !choseRefund || minutes != null && minutes < tiers.first().minimumMinutes) {
        return noAmount
    }

    val sizes = if (carrierSize == "unsure") listOf("large", "small") else listOf(carrierSize)
    val refund = ApprRules.rule("refund")
    val payableMinutes = minutes ?: tiers.first().minimumMinutes.toLong()
    val amounts = sizes.map { size ->
        if (choseRefund) {
            refund.value.jsonObject.getValue(size).jsonPrimitive.int
        } else {
            val sizeTiers = if (size == "large") large else small
            sizeTiers.last { payableMinutes >= it.minimumMinutes }.amount
        }
    }
    val cancellation = incidentType == "cancellation"
    val notice = ApprRules.rule(if (cancellation) "cancellation_notice" else "delay_notice")
    var reason = if (cancellation) "Cancellation under section ${notice.section}." else "Minimum compensation."
    if (toldDaysBefore == "unsure") {
        val maxDays = notice.value.jsonObject.getValue("max_days").jsonPrimitive.int
        reason += "\nonly if you were told $maxDays days or less before"
    }

    val section = if (choseRefund) refund.section else ApprRules.rule("original_ticket_arrival").section
    return AmountResult(amounts, section, reason)
}
