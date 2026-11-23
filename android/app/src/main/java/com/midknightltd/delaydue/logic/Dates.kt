package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long

data class ClaimDeadline(val date: String, val leapDayAdjusted: Boolean)

fun claimBy(incidentDate: String): ClaimDeadline? {
    val day = parseDay(incidentDate) ?: return null
    val limit = ApprRules.rule("claim_limit").value.jsonObject
    val anniversary = day.plusYears(limit.getValue("anniversary_years").jsonPrimitive.long)
    val date = formatDay(anniversary.minusDays(limit.getValue("days_before").jsonPrimitive.long)) ?: return null
    return ClaimDeadline(date, anniversary.dayOfMonth != day.dayOfMonth)
}

fun answerDue(receivedOn: String): String? {
    val day = parseDay(receivedOn) ?: return null
    val limit = ApprRules.rule("answer_limit").value.jsonObject
    return formatDay(day.plusDays(limit.getValue("days_after_receipt").jsonPrimitive.long))
}
