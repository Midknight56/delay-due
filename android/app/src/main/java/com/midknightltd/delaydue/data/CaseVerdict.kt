package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.AmountInput
import com.midknightltd.delaydue.logic.AmountResult
import com.midknightltd.delaydue.logic.ClaimDeadline
import com.midknightltd.delaydue.logic.amountFor
import com.midknightltd.delaydue.logic.claimBy
import com.midknightltd.delaydue.logic.compareReads
import com.midknightltd.delaydue.logic.delayMinutes
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import kotlinx.serialization.json.*

internal val caseClasses = listOf("control", "safety", "outside", "not_stated")

internal data class CaseVerdict(
    val minutes: Long?,
    val deadline: ClaimDeadline?,
    val reason: String?,
    val read: JsonObject?,
    val comparison: String?,
    val amount: AmountResult?,
)

internal fun JsonObject.caseText(key: String): String? = (get(key) as? JsonPrimitive)?.contentOrNull
internal fun JsonObject.caseRead(key: String): JsonObject? = get(key) as? JsonObject

private val flightFields = listOf("flight_no", "incident_date", "sched_arrival", "actual_arrival")

internal fun JsonObject.missingVerdictFields(): List<String> = flightFields.filter { field ->
    caseText(field) == null && (field != "actual_arrival" || caseText("incident_type") != "cancellation")
}

internal fun caseVerdict(record: JsonObject): CaseVerdict {
    val scheduled = record.caseText("sched_arrival")
    val actual = record.caseText("actual_arrival")
    val minutes = if (scheduled != null && actual != null) delayMinutes(scheduled, actual) else null
    val deadline = record.caseText("incident_date")?.let(::claimBy)
    val device = record.caseRead("device_read")
    val cloud = record.caseRead("cloud_read")
    val comparison = device?.let { compareReads(it, cloud) { read -> read.caseField("class") }.status }
    val reason = record.caseText("chosen_class") ?: (device ?: cloud)?.caseText("class")?.takeUnless { comparison == "differ" }
    val read = listOfNotNull(device, cloud).firstOrNull { it.caseText("class") == reason }
    val type = record.caseField("incident_type")
    val refund = record["chose_refund"] == JsonPrimitive(true)
    val ready = record.missingVerdictFields().isEmpty() && (minutes != null || actual == null)
    val amount = if (reason == null || !ready) null else amountFor(AmountInput(
        minutes, record.caseField("carrier_size"), record.caseField("told_days_before"), reason, refund, type,
    ))
    return CaseVerdict(minutes, deadline, reason, read, comparison, amount)
}

internal fun daysLeft(record: JsonObject, today: String): Long? = record.caseText("incident_date")?.let(::claimBy)?.let {
    ChronoUnit.DAYS.between(LocalDate.parse(today), LocalDate.parse(it.date))
}
