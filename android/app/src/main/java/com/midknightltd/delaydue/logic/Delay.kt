package com.midknightltd.delaydue.logic

private val arrivalPattern = Regex(
    """(\d{4}-\d{2}-\d{2})[Tt]([01]\d|2[0-3]):([0-5]\d):([0-5]\d)(?:\.(\d+))?([Zz]|([+-])([01]\d|2[0-3]):([0-5]\d))""",
)

private data class InstantParts(val seconds: Long, val fraction: String)

private fun instantParts(text: String): InstantParts? {
    val match = arrivalPattern.matchEntire(text) ?: return null
    val (date, hours, minutes, seconds, fraction, _, sign, offsetHours, offsetMinutes) = match.destructured
    val day = parseDay(date) ?: return null
    val offset = if (sign.isEmpty()) 0 else {
        (if (sign == "-") -1 else 1) * (offsetHours.toInt() * 60 + offsetMinutes.toInt())
    }
    val localMinutes = hours.toInt() * 60 + minutes.toInt()
    return InstantParts(day.toEpochDay() * 86_400 + (localMinutes - offset) * 60 + seconds.toInt(), fraction.trimEnd('0'))
}

/** Use the original ticket's scheduled arrival and the actual arrival, including on a replacement booking. */
fun delayMinutes(sched: String, actual: String): Long? {
    val start = instantParts(sched) ?: return null
    val end = instantParts(actual) ?: return null
    val wholeSeconds = end.seconds - start.seconds
    // Trimmed decimal strings sort in numerical order. Borrow a second if the end fraction is smaller.
    val secondsElapsed = wholeSeconds - if (end.fraction < start.fraction) 1 else 0
    return Math.floorDiv(secondsElapsed, 60L)
}
