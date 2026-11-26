package com.midknightltd.delaydue.ui

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import com.midknightltd.hybridkit.gate.GateState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.logic.delayMinutes
import com.midknightltd.delaydue.logic.parseDay
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*

private val numberPattern = Regex("[A-Z0-9]{2,8}")
private val offsetSuffix = Regex("""(Z|[+-]\d{2}:\d{2})$""", RegexOption.IGNORE_CASE)
private val timeFormat = DateTimeFormatter.ofPattern("HH:mm:ss", Locale.ROOT)

private fun arrivalTime(value: String): String {
    val stamp = value.trim().uppercase(Locale.ROOT)
    val zone = offsetSuffix.find(stamp) ?: return stamp
    return if (zone.range.first == 16) stamp.substring(0, 16) + ":00" + zone.value else stamp
}

private fun validTime(value: String) = delayMinutes(value, value) == 0L

@Composable
internal fun FlightSheet(core: Core, workspace: String, record: JsonObject, onSaved: () -> Unit) {
    var flight by rememberSaveable { mutableStateOf(record.caseText("flight_no").orEmpty()) }
    var date by rememberSaveable { mutableStateOf(record.caseText("incident_date").orEmpty()) }
    var scheduled by rememberSaveable { mutableStateOf(record.caseText("sched_arrival").orEmpty()) }
    var actual by rememberSaveable { mutableStateOf(record.caseText("actual_arrival").orEmpty()) }
    var type by rememberSaveable { mutableStateOf(record.caseField("incident_type")) }
    var size by rememberSaveable { mutableStateOf(record.caseField("carrier_size")) }
    var told by rememberSaveable { mutableStateOf(record.caseField("told_days_before")) }
    var refund by rememberSaveable { mutableStateOf(record["chose_refund"] == JsonPrimitive(true)) }
    var booking by rememberSaveable { mutableStateOf(record.caseText("booking_ref").orEmpty()) }
    var names by rememberSaveable {
        mutableStateOf((record["passenger_names"] as? JsonArray).orEmpty().joinToString("\n") { it.jsonPrimitive.content })
    }
    var paste by rememberSaveable { mutableStateOf<String?>(null) }
    var fromPaste by remember { mutableStateOf(emptySet<String>()) }
    var busy by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf("") }
    val context = LocalContext.current
    val dark = Tokens.p.dark
    val scope = rememberCoroutineScope()
    val gate by core.gate.state.collectAsState()

    fun source(field: String) {
        fromPaste = fromPaste + field
    }

    fun edit(field: String) {
        fromPaste = fromPaste - field
    }

    var noModel by rememberSaveable { mutableStateOf(false) }
    var omitted by remember { mutableStateOf(emptyList<String>()) }
    var pasteTimedOut by rememberSaveable { mutableStateOf(false) }
    QuietButton(S("flight.paste"), enabled = !busy, onClick = {
        pasteTimedOut = false
        scope.launch {
            // Booking paste is read only on this device (it holds the booking code and names), so with no on device
            // model there is no cloud fallback: say why and leave the fields to type.
            val checked = when (gate) {
                GateState.Checking, GateState.Missing, is GateState.Ready -> core.gate.refresh()
                else -> gate
            }
            val ready = checked is GateState.Ready
            noModel = !ready
            if (ready) paste = if (paste == null) "" else null
        }
    })
    if (noModel) {
        if (gate == GateState.Missing) Text(S("flight.no_model"), style = Type.small)
        else ReadModelNotice(core, gate)
    }
    if (omitted.isNotEmpty()) {
        val labels = omitted.map { key ->
            S(when (key) {
                "flight_no" -> "flight.number"
                "booking_ref" -> "flight.booking"
                else -> "flight.$key"
            })
        }
        Text(S("flight.paste_left_out") + ". " + labels.joinToString(", ") + ".", style = Type.small)
    }
    if (pasteTimedOut) ErrorLine(S("flight.read_timeout"))
    paste?.let { text ->
        HintField(S("flight.paste_label"), "", text, { paste = it.take(2000) })
        ActionButton(S("flight.read_paste"), primary = false, enabled = !busy && text.isNotBlank(), onClick = {
            busy = true
            omitted = emptyList()
            scope.launch {
                try {
                    if (gate is GateState.CanDownload || gate is GateState.Downloading || gate is GateState.DownloadFailed || gate is GateState.CheckFailed) {
                        noModel = true
                        return@launch
                    }
                    core.readBooking(text, onTimeout = { pasteTimedOut = true }, onOmitted = { omitted = it })?.let { fields ->
                        fields.caseText("flight_no")?.takeIf(numberPattern::matches)?.let { flight = it; source("number") }
                        fields.caseText("date")?.takeIf { parseDay(it) != null }
                            ?.let { date = it; source("date") }
                        fields.caseText("sched_arrival")?.takeIf(::validTime)?.let { scheduled = it; source("sched_arrival") }
                        fields.caseText("booking_ref")?.takeIf(String::isNotBlank)?.let { booking = it; source("booking") }
                        (fields["names"] as? JsonArray)?.takeIf { it.isNotEmpty() }?.let {
                            names = it.joinToString("\n") { name -> name.jsonPrimitive.content }
                            source("names")
                        }
                    }
                } finally {
                    busy = false
                    if (!noModel) paste = null
                }
            }
        })
    }
    HintField(S("flight.number"), "", flight, { edit("number"); flight = it.take(8) })
    if ("number" in fromPaste) Text(S("flight.paste_source"), style = Type.small)
    HintField(S("flight.date"), "YYYY-MM-DD", date, { edit("date"); date = it.take(10) })
    if ("date" in fromPaste) Text(S("flight.paste_source"), style = Type.small)
    QuietButton(S("flight.pick_date"), onClick = {
        val day = parseDay(date) ?: LocalDate.parse(core.env.today())
        pickFlightDate(context, dark, day) {
            edit("date")
            date = it.toString()
        }
    })
    ChoiceRow(S("flight.type"), options = listOf("delay", "cancellation").map { it to S("flight.$it") },
        selected = type, onSelect = { type = it })
    Text(S("flight.destination_time"), style = Type.small)
    ArrivalField("sched_arrival", scheduled, date, "sched_arrival" in fromPaste) { edit("sched_arrival"); scheduled = it }
    ArrivalField("actual_arrival", actual, date, false) { actual = it }
    ChoiceRow(S("flight.size"), options = listOf("large", "small", "unsure").map { it to S("flight.$it") },
        selected = size, onSelect = { size = it })
    ChoiceRow(S("flight.told"), options = listOf("14_or_less", "over_14", "unsure").map { it to S("flight.$it") },
        selected = told, onSelect = { told = it })
    TickLine(S("flight.refund"), refund, "flight-refund") { refund = it }
    HintField(S("flight.booking"), "", booking, { edit("booking"); booking = it.take(12) })
    Text(S(if ("booking" in fromPaste) "flight.paste_source" else "flight.private"), style = Type.small)
    HintField(S("flight.names"), "", names, { edit("names"); names = it })
    Text(S(if ("names" in fromPaste) "flight.paste_source" else "flight.names_hint"), style = Type.small)
    if (error.isNotEmpty()) ErrorLine(S(error))
    Pinned {
        ActionButton(S("flight.save"), primary = true, enabled = !busy, onClick = save@{
            val number = flight.trim().uppercase(Locale.ROOT)
            val scheduledTime = arrivalTime(scheduled)
            val actualTime = arrivalTime(actual)
            val people = names.lineSequence().map(String::trim).filter(String::isNotEmpty).toList()
            val required = record.caseField("state") in listOf("sent", "answered")
            val timeError = if (required) "flight.invalid_time" else "flight.invalid_draft_time"
            error = when {
                (required || number.isNotEmpty()) && !numberPattern.matches(number) -> "flight.invalid_number"
                (required || date.isNotEmpty()) && parseDay(date) == null -> "flight.invalid_date"
                (required || scheduledTime.isNotEmpty()) && !validTime(scheduledTime) -> timeError
                (actualTime.isNotEmpty() || (required && type == "delay")) && !validTime(actualTime) -> timeError
                people.size > 9 || people.any { it.length > 80 } -> "flight.invalid_names"
                else -> ""
            }
            if (error.isNotEmpty()) return@save
            val updated = core.updateCase(workspace, record.caseField("id")) { old -> JsonObject(old + buildJsonObject {
                put("flight_no", number.takeIf(String::isNotEmpty))
                put("incident_date", date.takeIf(String::isNotEmpty))
                put("incident_type", type)
                put("sched_arrival", scheduledTime.takeIf(String::isNotEmpty))
                put("actual_arrival", actualTime.takeIf(String::isNotEmpty))
                put("carrier_size", size)
                put("told_days_before", told)
                put("chose_refund", refund)
                put("booking_ref", booking.trim().takeIf(String::isNotEmpty)?.let(::JsonPrimitive) ?: JsonNull)
                put("passenger_names", if (people.isEmpty()) JsonNull else JsonArray(people.map(::JsonPrimitive)))
            }) }
            if (updated != null) onSaved() else error = "cases.save_failed"
        })
    }
}

/** At a large font a time like 2026-11-23T11:00:00-05:00 is wider than the field. An invisible break after the T
 *  lets it wrap between the date and the time, so the time stays whole on its own line. */
internal object BreakAfterDate : VisualTransformation {
    override fun filter(text: AnnotatedString): TransformedText {
        val at = text.text.indexOf('T')
        if (at < 0) return TransformedText(text, OffsetMapping.Identity)
        val shown = AnnotatedString(text.text.substring(0, at + 1) + "\u200B" + text.text.substring(at + 1))
        return TransformedText(shown, object : OffsetMapping {
            override fun originalToTransformed(offset: Int) = if (offset <= at) offset else offset + 1
            override fun transformedToOriginal(offset: Int) = if (offset <= at + 1) offset else offset - 1
        })
    }
}

@Composable
private fun ArrivalField(key: String, value: String, incidentDate: String, pasted: Boolean, onChange: (String) -> Unit) {
    val context = LocalContext.current
    val dark = Tokens.p.dark
    val day = parseDay(value.substringBefore('T')) ?: parseDay(incidentDate)
    HintField(S("flight.$key"), "YYYY-MM-DDThh:mm:ss-05:00", value, { onChange(it.take(40)) }, visualTransformation = BreakAfterDate)
    if (pasted) Text(S("flight.paste_source"), style = Type.small)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.inner)) {
        QuietButton(S("flight.pick_time"), enabled = day != null, onClick = {
            val selectedDay = day ?: return@QuietButton
            val clock = value.substringAfter('T', "").take(5)
            val time = runCatching { LocalTime.parse(clock) }.getOrDefault(LocalTime.NOON)
            val offset = offsetSuffix.find(value)?.value.orEmpty()
            pickFlightTime(context, dark, time) {
                onChange(selectedDay.toString() + "T" + it.format(timeFormat) + offset)
            }
        })
    }
}
