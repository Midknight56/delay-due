package com.midknightltd.delaydue.data

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

object Format {
    private val dateOnlyFormat = DateTimeFormatter.ofPattern("EEE d MMM", Locale.US)
    private val dateTimeFormat = DateTimeFormatter.ofPattern("EEE d MMM, h:mm a", Locale.US)
    private val zone = ZoneId.systemDefault()

    fun date(isoDate: String): String {
        return runCatching {
            val d = LocalDate.parse(isoDate.take(10))
            dateOnlyFormat.format(d)
        }.getOrDefault(isoDate)
    }

    fun dateTime(isoTimestamp: String): String {
        return runCatching {
            val instant = Instant.parse(isoTimestamp)
            val zdt = instant.atZone(zone)
            dateTimeFormat.format(zdt)
        }.getOrElse { date(isoTimestamp) }
    }

    fun clock(epochMs: Long): String {
        val instant = Instant.ofEpochMilli(epochMs)
        val zdt = instant.atZone(zone)
        return DateTimeFormatter.ofPattern("h:mm a", Locale.US).format(zdt)
    }
}
