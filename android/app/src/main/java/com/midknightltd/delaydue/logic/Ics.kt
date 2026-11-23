package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

private val utcTimestamp = Regex("""(\d{4}-\d{2}-\d{2})T([01]\d|2[0-3]):([0-5]\d):([0-5]\d)(?:\.\d+)?Z""")

fun remindersIcs(caseId: String, claimBy: String?, answerDue: String?, generatedAt: String): String? {
    val domain = Shared.json("schemas/domain_enums.json").getValue("\$defs").jsonObject
    val caseIdPattern = Regex(domain.getValue("record_id").jsonObject.getValue("pattern").jsonPrimitive.content)
    val timestamp = utcTimestamp.matchEntire(generatedAt) ?: return null
    val (day, hour, minute, second) = timestamp.destructured
    if (!caseIdPattern.matches(caseId) || parseDay(day) == null || (claimBy == null && answerDue == null) ||
        claimBy != null && parseDay(claimBy) == null ||
        answerDue != null && parseDay(answerDue) == null
    ) return null

    val stamp = day.replace("-", "") + "T" + hour + minute + second + "Z"
    fun event(kind: String, date: String, title: String) = listOf(
        "BEGIN:VEVENT",
        "UID:$caseId-$kind@delay-due",
        "DTSTAMP:$stamp",
        "DTSTART;VALUE=DATE:${date.replace("-", "")}",
        "SUMMARY:$title",
        "END:VEVENT",
    )
    val lines = buildList {
        addAll(listOf("BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Delay Due//Reminders//EN", "CALSCALE:GREGORIAN"))
        if (claimBy != null) addAll(event("claim-by", claimBy, "Claim by"))
        if (answerDue != null) addAll(event("answer-due", answerDue, "Answer due"))
        add("END:VCALENDAR")
        add("")
    }
    // All values are ASCII. Only a UID using a long case ID can exceed 75 octets.
    return lines.joinToString("\r\n") { line ->
        if (line.length <= 75) line else line.take(75) + "\r\n " + line.drop(75)
    }
}
