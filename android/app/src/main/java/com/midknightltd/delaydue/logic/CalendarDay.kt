package com.midknightltd.delaydue.logic

import java.time.LocalDate
import java.time.format.DateTimeParseException

private val dayPattern = Regex("""\d{4}-\d{2}-\d{2}""")

internal fun parseDay(text: String): LocalDate? {
    if (!dayPattern.matches(text)) return null
    return try {
        LocalDate.parse(text)
    } catch (_: DateTimeParseException) {
        null
    }
}

internal fun formatDay(day: LocalDate): String? = day.toString().takeIf(dayPattern::matches)
