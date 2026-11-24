package com.midknightltd.delaydue.ui

import android.content.ClipData
import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.core.content.FileProvider
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.ReminderEdit
import com.midknightltd.delaydue.data.caseCalendar
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.caseReminders
import com.midknightltd.delaydue.data.optionalText
import com.midknightltd.delaydue.data.receiptDate
import com.midknightltd.delaydue.data.saveReminder
import com.midknightltd.delaydue.logic.parseDay
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import java.io.File

internal fun reminderSummary(record: JsonObject, today: String): String {
    if (record.caseField("state") == "answered") return S("cases.state_answered")
    val (claim, answer, state) = caseReminders(record, today)
    if (state != "none") return S("reminders.$state")
    return when {
        answer != null -> S("reminders.answer_due") + " " + displayDay(answer)
        claim != null -> S("reminders.claim_by") + " " + displayDay(claim)
        else -> S("reminders.none")
    }
}

@Composable
internal fun DateEntry(label: String, tag: String, value: String, enabled: Boolean = true, change: (String) -> Unit) {
    OutlinedTextField(
        value = value, onValueChange = { change(it.take(10)) }, label = { Text(S(label)) }, singleLine = true, enabled = enabled,
        supportingText = { Text(S("reminders.date_format"), style = Type.small) }, textStyle = Type.body,
        colors = caseInputColors(), modifier = Modifier.fillMaxWidth().testTag(tag),
    )
}

@Composable
internal fun caseInputColors() = OutlinedTextFieldDefaults.colors(
    focusedTextColor = Tokens.p.text,
    unfocusedTextColor = Tokens.p.text,
    cursorColor = Tokens.p.focus,
    focusedBorderColor = Tokens.p.focus,
    unfocusedBorderColor = Tokens.p.line,
    focusedLabelColor = Tokens.p.text,
    unfocusedLabelColor = Tokens.p.secondText,
    focusedSupportingTextColor = Tokens.p.secondText,
    unfocusedSupportingTextColor = Tokens.p.secondText,
)

@Composable
internal fun DateAction(tag: String, label: String, button: String, initial: String, save: (String) -> Unit) {
    var date by remember(initial) { mutableStateOf(initial) }
    DateEntry(label, tag, date) { date = it }
    ActionButton(S(button), enabled = parseDay(date) != null, onClick = { save(date) })
}

@Composable
internal fun ReminderContents(core: Core, workspaceId: String, record: JsonObject) {
    val today = core.today()
    val (claim, answer, state, claimLeapAdjusted) = caseReminders(record, today)
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var error by remember { mutableStateOf<String?>(null) }
    val sent = record.optionalText("sent_on")
    val answered = record.optionalText("answered_on")

    fun save(edit: ReminderEdit, date: String) {
        error = if (core.saveReminder(workspaceId, record.caseField("id"), edit, date)) null else "reminders.save_failed"
    }

    Text(S("reminders.$state"), style = Type.bodyBold)
    if (claim != null) CardBox {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            SectionTitle(S("reminders.claim_by"))
            Text(displayDay(claim), style = Type.body)
            if (claimLeapAdjusted) Text(S("reminders.leap_day"), style = Type.small)
        }
    }
    if (answer != null) CardBox {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            SectionTitle(S("reminders.answer_due"))
            Text(displayDay(answer), style = Type.body)
            Text(S("reminders.after_receipt"), style = Type.small)
        }
    }
    if (claim != null || answer != null) ActionButton(S("reminders.calendar"), onClick = {
        val ics = caseCalendar(record, core.now())
        scope.launch {
            val shared = runCatching {
                checkNotNull(ics)
                val file = withContext(Dispatchers.IO) {
                    File(context.cacheDir, "export/delay-due-${core.newId()}.ics").apply {
                        parentFile?.mkdirs()
                        writeText(ics)
                    }
                }
                val uri = FileProvider.getUriForFile(context, "${context.packageName}.copies", file)
                val share = Intent(Intent.ACTION_SEND).apply {
                    type = "text/calendar"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    clipData = ClipData.newUri(context.contentResolver, S("reminders.calendar"), uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                context.startActivity(Intent.createChooser(share, S("reminders.calendar")))
            }.isSuccess
            error = if (shared) null else "reminders.calendar_failed"
        }
    })
    if (sent != null) Text(S("reminders.sent_on") + " " + displayDay(sent), style = Type.small)
    if (answered != null) Text(S("reminders.answered_on") + " " + displayDay(answered), style = Type.small)
    if (sent != null) {
        DateAction("received-on", "reminders.received_on", "reminders.save_received", record.receiptDate() ?: sent) {
            save(ReminderEdit.Received, it)
        }
    }
    if (record.caseField("state") != "answered") {
        if (sent == null) {
            val missing = verdictMissingLine(record)
            if (missing != null) Text(missing, style = Type.small)
            else DateAction("sent-on", "reminders.sent_on", "reminders.mark_sent", today) { save(ReminderEdit.Sent, it) }
        } else {
            DateAction("answered-on", "reminders.answered_on", "reminders.mark_answered", today) { save(ReminderEdit.Answered, it) }
        }
    }
    error?.let { ErrorLine(S(it)) }
}
