package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.delayMinutes
import com.midknightltd.delaydue.logic.parseDay
import com.midknightltd.hybridkit.guard.ValueReaders
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlinx.serialization.json.*

private val bookingKeys = listOf("flight_no", "date", "sched_arrival", "booking_ref", "names")
private const val MONTH = "(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)"
private const val NAMED_DAY = """(?:$MONTH\.?[ \t]+\d{1,2}|\d{1,2}[ \t]+$MONTH\.?)"""
private val spanishMonths = listOf(
    "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
    "septiembre|setiembre", "octubre", "noviembre", "diciembre",
)
private val frenchMonths = listOf(
    "janvier", """f[e\u00E9]vrier""", "mars", "avril", "mai", "juin", "juillet",
    """ao[u\u00FB]t""", "septembre", "octobre", "novembre", """d[e\u00E9]cembre""",
)
private val spanishDay = """\d{1,2}[ \t]+de[ \t]+(?:${spanishMonths.joinToString("|")})[ \t]+de[ \t]+\d{4}"""
private val frenchDay = """\d{1,2}[ \t]+(?:${frenchMonths.joinToString("|")})[ \t]+\d{4}"""
private const val YEAR_MONTH_DAY = """\d{4}\u5E74\d{1,2}\u6708\d{1,2}\u65E5"""
private val dateToken = """(?<![\w/.-])(?:\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}|$YEAR_MONTH_DAY|$spanishDay|$frenchDay|$NAMED_DAY(?:,?[ \t]+\d{4})?)(?=T\d{2}:|[^\w/]|$)"""
private val dates = Regex(dateToken, RegexOption.IGNORE_CASE)
private const val OTHER_EVENT_LABEL = """(?:booked|issued|sent|printed|dated)(?:[ \t]+on)?|(?:booking|issue|sent|print|printed)[ \t]+date|date[ \t]+(?:of[ \t]+(?:booking|issue|sending|printing)|booked|issued|sent|printed)"""
private const val WEEKDAY = """(?:Mon(?:day)?|Tue(?:s(?:day)?)?|Wed(?:s|nesday)?|Thu(?:r(?:s(?:day)?)?)?|Fri(?:day)?|Sat(?:urday)?|Sun(?:day)?)\.?"""
private const val CLOCK_TIME = """\d{1,2}(?:[:.]\d{2}(?::\d{2})?)?[ \t]*[ap]m|\d{1,2}[:.]\d{2}(?::\d{2})?"""
private const val OTHER_EVENT_DETAILS = """(?:(?:on|$WEEKDAY|(?:at[ \t]+)?(?:$CLOCK_TIME))(?:[ \t]*,[ \t]*|[ \t]+)){0,3}"""
private val otherEventDate = Regex(
    """(\b(?:$OTHER_EVENT_LABEL)\b[ \t]*(?:[:\u2013\u2014-][ \t]*)?(?:(?:\r\n?|\n)[ \t]*)?)$OTHER_EVENT_DETAILS$dateToken""",
    RegexOption.IGNORE_CASE,
)
private const val LOCAL_ARRIVAL = """arriv[e\u00E9]e|llegada"""
private val event = Regex("""\b(?:(dep(?:art(?:ure|s|ing|ed)?)?|d\u00E9part|leav(?:e|es|ing)|takeoff)|((?:(?:actual|scheduled|planned|estimated)\s+)?(?:$LOCAL_ARRIVAL|arr(?:ive[sd]?|ival|iving)?|lands?|landed|landing|ETA)))\b""", RegexOption.IGNORE_CASE)
private val actual = Regex("""^actual\b""", RegexOption.IGNORE_CASE)
private val segmentBreak = Regex("""[;|\r\n]""")
private val dateSegmentBreak = Regex("""[;|\r\n]|[.!?](?=[ \t]+[A-Z])""", RegexOption.IGNORE_CASE)
private val unrelatedDate = Regex("""\b(?:ticket sold|booking window|travel window|(?:actual )?arr(?:ival|ive[sd]?|iving)?|landing|landed|lands?|ETA|$LOCAL_ARRIVAL)\b""", RegexOption.IGNORE_CASE)
private val yearToken = Regex("""(?:^\d{4}[-/.\u5E74]|\d{4}$)""")
private val namedDay = Regex(NAMED_DAY, RegexOption.IGNORE_CASE)
private val windowLabel = Regex("""\b(?:booking|travel)[ \t]+window[ \t:]+($dateToken)[ \t]+to[ \t]+($dateToken)""", RegexOption.IGNORE_CASE)
private val numericWrittenDay = Regex("""(\d{4})\u5E74(\d{1,2})\u6708(\d{1,2})\u65E5""")
private val namedWrittenDay = Regex("""(\d{1,2})[ \t]+(?:(de)[ \t]+)?([a-z\u00E9\u00FB]+)[ \t]+(?:de[ \t]+)?(\d{4})""", RegexOption.IGNORE_CASE)
private val clock = Regex("""(?:(?<=\d)T|(?<![\w.:/]))($CLOCK_TIME)[ \t]*(?:local[ \t]*)?\(?[ \t]*(?:(?:UTC|GMT)[ \t]*)?([+-]\d{2}:\d{2}|Z|UTC|GMT)(?![\w:+-])""", RegexOption.IGNORE_CASE)
private val secondsPattern = Regex(""":\d{2}:([0-5]\d)$""")
private const val FLIGHT_NUMBER = """(?:[A-Z][A-Z0-9]|[0-9][A-Z])[ \t]*\d{1,4}[A-Z]?"""
private val flightShape = Regex(FLIGHT_NUMBER, RegexOption.IGNORE_CASE)
private val flightToken = Regex("""(?<![\w/-])$FLIGHT_NUMBER(?![\w/-])""", RegexOption.IGNORE_CASE)
private val flightLabel = Regex("""\bflight(?:[ \t]+(?:no\.?|number))?[ \t:#]*($FLIGHT_NUMBER)(?![\w/-])""", RegexOption.IGNORE_CASE)
private const val CODE_LABEL = """(?:PNR|BOOK[I1L]NG[ \t]+(?:REF(?:ERENCE)?|CODE)|BOOK[I1L]NG(?=[ \t]*:)|RECORD[ \t]+LOCATOR|CONFIRMATION(?:[ \t]+(?:CODE|NUMBER))?|REF(?:ERENCE)?)"""
private val ref = Regex("""\b$CODE_LABEL\b[ \t]*:?[ \t]*(?:\r?\n[ \t]*)?([A-Z0-9]{6}|[A-Z0-9]{2,4}(?:[ \t]+|\r?\n[ \t]*)[A-Z0-9]{2,4})(?![A-Z0-9])""", RegexOption.IGNORE_CASE)
private val refShape = Regex("[A-Z0-9]{6}", RegexOption.IGNORE_CASE)
private val spacing = Regex("""[ \t\r\n]""")
private val nameShape = Regex("""[\p{L}\p{M}][\p{L}\p{M}.'\u2019 -]*\p{L}""")
private const val BUYER_ROLE = "(?:buyer|booker|purchaser|payer)"
private const val BUYER_LABEL =
    """\b(?:(?:booked|bought|purchased|paid(?:[ \t]+for)?)[ \t]+by|$BUYER_ROLE(?:['\u2019]s)?(?:[ \t]+name)?)\b""" +
    """(?:[ \t]+(?:is|was)\b)?(?:[ \t\r\n]+|[ \t]*[:=\u2013\u2014-][ \t\r\n]*)["'\u2018\u2019\u201C\u201D]?"""
private const val BUYER_DESCRIPTION =
    """(?:[ \t]+(?:is|was)[ \t]+(?:the[ \t]+)?$BUYER_ROLE\b|[ \t]*\([ \t]*$BUYER_ROLE[ \t]*\)|""" +
    """[ \t]+(?:booked|bought|purchased|paid[ \t]+for)[ \t]+(?:the|this|a|an|their)[ \t]+(?:booking|ticket|flight|trip|fare|reservation)\b)"""

private fun compact(value: String) = value.replace(spacing, "").uppercase(Locale.ROOT)
private fun sourceHas(source: String, value: String) =
    Regex("""(?<![\p{L}\p{N}])""" + Regex.escape(value) + """(?![\p{L}\p{N}])""").containsMatchIn(source)

private fun namedAsBuyer(source: String, name: String): Boolean {
    val writtenName = Regex.escape(name)
    return Regex(
        """(?:$BUYER_LABEL$writtenName(?![\p{L}\p{N}])|(?<![\p{L}\p{N}])$writtenName$BUYER_DESCRIPTION)""",
        RegexOption.IGNORE_CASE,
    ).containsMatchIn(source)
}

private const val NO_TRAVEL = """(?:""" +
    """(?:(?:is|are|was|were)[ \t]+)?not[ \t]+(?:travell?ing|flying|(?:a[ \t]+)?(?:travell?er|passenger))|""" +
    """(?:not|(?:do|does|did|will)[ \t]+not|(?:don|doesn|didn|won)['\u2019]t)[ \t]+(?:travel|fly)|""" +
    """no[ \t]+(?:viaja(?:n|r[\u00E1n]?)?|vuelan?|volar[\u00E1]?)|ne[ \t]+voyage(?:nt|ra)?[ \t]+pas)"""

private fun namedAsNotTravelling(source: String, name: String): Boolean {
    val writtenName = Regex.escape(name)
    // Match a predicate attached to this name, or a label that starts a clause.
    val afterName = """(?<![\p{L}\p{M}\p{N}])$writtenName["'\u2019\u201D]?(?:[ \t]+|[ \t]*[,;:(\u2013\u2014-][ \t]*|[ \t]*\r?\n[ \t]*)""" +
        """(?:(?:he|she|they|il|elle|[\u00E9]l|ella)[ \t]+)?$NO_TRAVEL(?![\p{L}\p{M}\p{N}]|[ \t]*:)"""
    val label = """(?:^|[.!?;|\r\n])[ \t]*$NO_TRAVEL[ \t]*:[ \t]*["'\u2018\u201C]?$writtenName(?![\p{L}\p{M}\p{N}])"""
    return Regex("$afterName|$label", RegexOption.IGNORE_CASE).containsMatchIn(source)
}

private fun checkedDay(year: String, month: String, day: String): String? {
    val normalized = "$year-${month.padStart(2, '0')}-${day.padStart(2, '0')}"
    return normalized.takeIf { parseDay(it) != null }
}

private fun readWrittenDay(value: String): String? {
    numericWrittenDay.matchEntire(value)?.let { match ->
        val (year, month, day) = match.destructured
        return checkedDay(year, month, day)
    }
    val named = namedWrittenDay.matchEntire(value) ?: return ValueReaders.date(value, "")
    val (day, de, month, year) = named.destructured
    val months = if (de.isNotEmpty()) spanishMonths else frenchMonths
    val index = months.indexOfFirst { Regex(it, RegexOption.IGNORE_CASE).matches(month) }
    return if (index == -1) ValueReaders.date(value, "") else checkedDay(year, (index + 1).toString(), day)
}

private fun sectionDate(section: String, impliedYear: String? = null): String? {
    val written = dates.findAll(section).map { it.value }.distinct().singleOrNull() ?: return null
    if (yearToken.containsMatchIn(written)) return readWrittenDay(written)
    return if (impliedYear != null && namedDay.matches(written)) ValueReaders.date("$written $impliedYear", "") else null
}

private data class EventSection(val label: String, val departure: Boolean, val text: String)

private fun bookingDates(paste: String, reported: String?, reportedArrival: String?): Pair<String?, String?> {
    val source = paste.replace(otherEventDate, "$1 ")
    val markers = event.findAll(source).toList()
    val sections = markers.mapIndexed { index, match ->
        EventSection(match.value, match.groups[1] != null,
            source.substring(match.range.last + 1, markers.getOrNull(index + 1)?.range?.first ?: source.length)
                .split(segmentBreak, limit = 2).first().trim().trimStart(':', ' '))
    }
    val departures = sections.filter { it.departure }
    val arrivalSection = sections.singleOrNull { !it.departure && !actual.containsMatchIn(it.label) }?.text
    // A named booking window supplies the year only to a date within its bounds.
    val window = windowLabel.find(source)
    val end = window?.groupValues?.get(2)?.let(::readWrittenDay)
    val year = end?.take(4)
    val start = year?.let { sectionDate(window.groupValues[1], it) }
    fun withinWindow(section: String): String? {
        val candidate = year?.let { sectionDate(section, it) }
        return if (start != null && candidate != null && candidate in start..end) candidate else null
    }
    val writtenArrivalDay = arrivalSection?.let { sectionDate(it) ?: withinWindow(it) }
    val departure = departures.singleOrNull()?.text
    var date = departure?.let { sectionDate(it) ?: withinWindow(it) }
    if (!departure.isNullOrEmpty() && date == null) {
        // Adjacent travel dates can share the one written year. A year boundary stays open.
        if (writtenArrivalDay != null) {
            val candidate = sectionDate(departure, writtenArrivalDay.take(4))
            val days = candidate?.let { ChronoUnit.DAYS.between(parseDay(it), parseDay(writtenArrivalDay)) }
            if (days != null && days in 0L..2L) date = candidate
        }
    } else if (departures.isEmpty() && reported != null) {
        val written = source.split(dateSegmentBreak).asSequence().filterNot(unrelatedDate::containsMatchIn)
            .flatMap { part -> dates.findAll(part.replace(Regex("\\b\\d{4}-\\d{2}-\\d{2}T(?=\\d{2}:\\d{2})", RegexOption.IGNORE_CASE), " "))
                .map { it.value } }.distinct().singleOrNull()
        val normalized = written?.let(::readWrittenDay)
        if (normalized != null && normalized == ValueReaders.date(reported, "")) date = normalized
    }

    val timeMatch = arrivalSection?.let { clock.findAll(it).singleOrNull() }
    var arrival = if (writtenArrivalDay != null && timeMatch != null) {
        val (written, zone) = timeMatch.destructured
        val seconds = secondsPattern.find(written)?.groupValues?.get(1) ?: "00"
        val time = ValueReaders.time(written.trim().replace('.', ':').replace(Regex("""(:\d{2}):[0-5]\d$"""), "$1"))
        val offset = if (zone.uppercase(Locale.ROOT) in setOf("UTC", "GMT", "Z")) "Z" else zone
        time?.let { writtenArrivalDay + "T$it:$seconds$offset" }
            ?.takeIf { !written.startsWith("24:") && delayMinutes(it, it) == 0L }
    } else null
    // In the plain row layout, a separate day and one complete time can be copied as written.
    if (sections.isEmpty() && date != null && reportedArrival != null && !Regex("\\bactual\\b", RegexOption.IGNORE_CASE).containsMatchIn(source)) {
        val written = source.lineSequence().map(String::trim).filter { delayMinutes(it, it) == 0L }.distinct().singleOrNull()
        if (written == reportedArrival.trim()) arrival = written
    }
    return date to arrival
}

internal data class CheckedBooking(val fields: JsonObject, val leftOut: List<String>)

internal fun checkBookingFields(candidate: JsonObject, source: String, repaired: List<String>): CheckedBooking {
    fun text(key: String) = (candidate[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
    val leftOut = bookingKeys.filterTo(linkedSetOf()) { it in repaired }
    val references = ref.findAll(source).map { compact(it.groupValues[1]) }.filter { code ->
        refShape.matches(code) && code.any { it in 'A'..'Z' } && code.any { it in '0'..'9' }
    }.toList()
    val labelledFlight = flightLabel.findAll(source).map { compact(it.groupValues[1]) }.toList()
    val tokens = flightToken.findAll(source.replace(ref, "")).map { compact(it.value) }.toSet()
    val proposedFlight = text("flight_no")?.trim()?.takeIf(flightShape::matches)?.let(::compact)
    val copiedFlight = proposedFlight?.takeIf { it in tokens && it !in references }
    val flight = if (labelledFlight.isEmpty()) copiedFlight else labelledFlight.distinct().singleOrNull()

    val (date, arrival) = bookingDates(source, text("date"), text("sched_arrival"))
    val proposedRef = text("booking_ref").orEmpty().trim()
    val booking = if (references.isNotEmpty()) references.distinct().singleOrNull()
        else proposedRef.takeIf { refShape.matches(it) && compact(it) !in tokens && sourceHas(source, it) }
    val names = (candidate["names"] as? JsonArray).orEmpty()
    val copiedNames = names.filter { element ->
        val name = (element as? JsonPrimitive)?.takeIf { it.isString }?.content
        name != null && nameShape.matches(name) && sourceHas(source, name) &&
            !namedAsBuyer(source, name) && !namedAsNotTravelling(source, name)
    }
    if (copiedNames.size != names.size) leftOut.add("names")
    val fields = buildJsonObject {
        flight?.let { put("flight_no", it) }
        date?.let { put("date", it) }
        arrival?.let { put("sched_arrival", it) }
        booking?.let { put("booking_ref", it) }
        if (copiedNames.isNotEmpty()) put("names", JsonArray(copiedNames))
    }
    for (key in bookingKeys) {
        if (key == "names") continue
        if (key in fields) leftOut.remove(key)
        else if (!text(key).isNullOrBlank()) leftOut.add(key)
    }
    return CheckedBooking(fields, leftOut.toList())
}
