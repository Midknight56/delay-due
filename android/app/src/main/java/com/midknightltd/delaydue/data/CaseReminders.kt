package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.answerDue
import com.midknightltd.delaydue.logic.claimBy
import com.midknightltd.delaydue.logic.parseDay
import com.midknightltd.delaydue.logic.remindersIcs
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonPrimitive
import java.time.temporal.ChronoUnit

internal enum class ReminderEdit { Sent, Received, Answered }
internal data class CaseReminders(val claim: String?, val answer: String?, val state: String, val claimLeapAdjusted: Boolean = false)

internal fun JsonObject.receiptDate() = optionalText("received_on") ?: optionalText("sent_on")

internal fun caseReminders(record: JsonObject, today: String): CaseReminders {
    val deadline = record.caseText("incident_date")?.let(::claimBy)
    val claim = deadline?.date
    val answer = record.receiptDate()?.let(::answerDue)
    val now = parseDay(today)
    val pending = listOfNotNull(
        claim.takeIf { record.optionalText("sent_on") == null },
        answer.takeIf { record.optionalText("answered_on") == null },
    )
    val days = if (now == null) null else pending.mapNotNull(::parseDay).minOfOrNull { ChronoUnit.DAYS.between(now, it) }
    val state = when {
        days == null -> "none"
        days < 0 -> "overdue"
        days <= 14 -> "soon"
        else -> "none"
    }
    return CaseReminders(claim, answer, state, deadline?.leapDayAdjusted == true)
}

internal fun caseCalendar(record: JsonObject, generatedAt: String): String? {
    val claim = record.caseText("incident_date")?.let(::claimBy)?.date
    val answer = record.receiptDate()?.let(::answerDue)
    return remindersIcs(record.caseField("id"), claim, answer, generatedAt)
}

internal fun Core.saveReminder(workspaceId: String, caseId: String, edit: ReminderEdit, day: String): Boolean {
    if (parseDay(day) == null) return false
    val path = "cases/$caseId"
    return save({ current ->
        if (current.record?.id != workspaceId) return@save null
        val row = current.domainRecords[path] ?: return@save null
        val sent = row.optionalText("sent_on")
        val answered = row.optionalText("answered_on")
        if (edit != ReminderEdit.Received && (row.caseField("state") == "answered" || answered != null)) return@save null
        val revision = row.getValue("revision").jsonPrimitive.int
        if (revision >= 1_000_000) return@save null
        val changes = when (edit) {
            ReminderEdit.Sent -> if (sent != null || row.missingVerdictFields().isNotEmpty()) return@save null
                else mapOf("sent_on" to day, "received_on" to day, "state" to "sent")
            ReminderEdit.Received -> if (sent == null || day < sent || answered != null && day > answered) return@save null
                else mapOf("received_on" to day)
            ReminderEdit.Answered -> if (sent == null || day < (row.receiptDate() ?: sent)) return@save null
                else mapOf("answered_on" to day, "state" to "answered")
        }.mapValues { JsonPrimitive(it.value) }
        val updated = JsonObject(row + changes + mapOf("revision" to JsonPrimitive(revision + 1), "updated_at" to JsonPrimitive(now())))
        current.copy(domainRecords = current.domainRecords + (path to updated))
    }, path)
}
