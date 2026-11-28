package com.midknightltd.delaydue.ui

import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.platform.LocalDensity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.ReminderEdit
import com.midknightltd.delaydue.data.WrittenLetter
import com.midknightltd.delaydue.data.canExportLetter
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.caseText
import com.midknightltd.delaydue.data.fillCaseLetter
import com.midknightltd.delaydue.data.hasLetterSlots
import com.midknightltd.delaydue.data.letterHasNoAmount
import com.midknightltd.delaydue.data.caseVerdict
import com.midknightltd.delaydue.data.saveReminder
import com.midknightltd.delaydue.logic.LetterDraft
import com.midknightltd.delaydue.logic.writeLetterPdf
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject

private val missingSlots = mapOf(
    "NAME" to ("letter.missing_name" to CaseSection.Flight),
    "BOOKING" to ("letter.missing_booking" to CaseSection.Flight),
    "AMOUNT" to ("letter.missing_amount" to CaseSection.Verdict),
    "SECTION" to ("letter.missing_section" to CaseSection.Verdict),
)

@Composable
private fun LetterField(label: String, value: String, editing: Boolean, change: (String) -> Unit) {
    OutlinedTextField(
        value = value, onValueChange = change, readOnly = !editing, label = { Text(S(label)) },
        textStyle = Type.body, colors = caseInputColors(), modifier = Modifier.fillMaxWidth(),
    )
}

/** The Case row line for Letter after Write: the first thing to add, else the letter's subject. */
internal fun writtenLetterLine(record: JsonObject, written: WrittenLetter): Pair<String, Boolean> {
    val filled = fillCaseLetter(record, written.draft)
    val fix = filled.unfilledSlots.firstOrNull()?.let { missingSlots[it]?.first ?: "letter.missing_other" }
    val letter = written.edited ?: LetterDraft(filled.subject, filled.body)
    return if (fix != null) S(fix) to false else letter.subject to (filled.canExport && letter.canExportLetter())
}

private val slotPattern = Regex("""\{\{([^{}\r\n]*)\}\}""")

private fun showSlots(text: String): String = slotPattern.replace(text) {
    val label = when (it.groupValues[1]) {
        "NAME" -> "letter.slot_name"
        "BOOKING" -> "letter.slot_booking"
        "AMOUNT" -> "letter.slot_amount"
        "SECTION" -> "letter.slot_section"
        else -> "letter.slot_other"
    }
    "[" + S(label) + "]"
}

@Composable
internal fun LetterContents(
    core: Core,
    workspaceId: String,
    record: JsonObject,
    written: WrittenLetter?,
    writing: Boolean,
    saveEdit: (LetterDraft) -> Unit,
    open: (CaseSection) -> Unit,
    write: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var edited by remember(written) { mutableStateOf<LetterDraft?>(null) }
    var editing by remember(written) { mutableStateOf(false) }
    var copied by remember(written) { mutableStateOf(false) }
    var exporting by remember { mutableStateOf(false) }
    var error by remember(written) { mutableStateOf<String?>(null) }
    val filled = written?.let { fillCaseLetter(record, it.draft) }
    val letter = edited ?: written?.edited ?: filled?.let { LetterDraft(it.subject, it.body) }
    val ready = filled?.canExport == true && letter?.canExportLetter() == true && !writing && !exporting
    val sent = record.caseText("sent_on")

    fun export(failure: String, action: () -> Unit) {
        copied = false
        error = if (runCatching(action).isSuccess) null else failure
    }

    // With no amount on the Verdict, no claim letter: say so, with the way to the Verdict.
    val noAmount = record.letterHasNoAmount()
    if (noAmount) {
        Text(verdictAmount(caseVerdict(record)).orEmpty(), style = Type.body)
        ActionButton(S("letter.open_verdict"), primary = false, onClick = { open(CaseSection.Verdict) })
    }
    if (!noAmount) ActionButton(S("letter.write"), primary = false, enabled = !writing && !exporting, icon = "edit_note", onClick = {
        edited = null
        editing = false
        copied = false
        error = null
        write()
    })
    if (writing) WaitCard(S("letter.writing"))
    if (written?.short == true && !noAmount) Text(S("letter.short"), style = Type.small)
    if (letter != null && filled != null && !noAmount) {
        LetterField("letter.subject", if (filled.canExport) letter.subject else showSlots(letter.subject), editing) {
            edited = letter.copy(subject = it)
        }
        LetterField("letter.body", if (filled.canExport) letter.body else showSlots(letter.body), editing) {
            edited = letter.copy(body = it)
        }
        val fixes = filled.unfilledSlots.map { missingSlots[it] }.distinct()
        for (fix in fixes) Text(S(fix?.first ?: "letter.missing_other"), style = Type.small)
        if (filled.canExport && letter.hasLetterSlots()) Text(S("letter.missing_other"), style = Type.small)
        for (target in fixes.mapNotNull { it?.second }.distinct()) {
            val label = if (target == CaseSection.Flight) "letter.open_flight" else "letter.open_verdict"
            ActionButton(S(label), onClick = { open(target) })
        }
        // Edit, Copy and PDF side by side when each has room for its icon and word; under each other otherwise.
        ButtonGroup(3) { cell ->
        ActionButton(S(if (editing) "common.done" else "letter.edit"), onClick = {
            if (editing) edited?.let(saveEdit)
            editing = !editing
        }, modifier = cell,
            kind = ActionKind.Second, enabled = filled.canExport, icon = if (editing) "check" else "edit")
        ActionButton(S("letter.copy"), kind = ActionKind.Second, modifier = cell, icon = "content_copy", enabled = ready, onClick = {
            export("letter.copy_failed") {
                val clipboard = checkNotNull(context.getSystemService(ClipboardManager::class.java))
                clipboard.setPrimaryClip(ClipData.newPlainText(S("case.letter"), letter.subject + "\n\n" + letter.body))
                copied = true
            }
        })
        ActionButton(S("letter.pdf"), kind = ActionKind.Second, modifier = cell, icon = "picture_as_pdf", enabled = ready, onClick = {
            exporting = true
            error = null
            copied = false
            scope.launch {
                try {
                    val file = withContext(Dispatchers.IO) {
                        File(context.cacheDir, "export/claim-${core.newId()}.pdf").apply {
                            parentFile?.mkdirs()
                            outputStream().use { writeLetterPdf(letter, it) }
                        }
                    }
                    val uri = FileProvider.getUriForFile(context, "${context.packageName}.copies", file)
                    val share = Intent(Intent.ACTION_SEND).setType("application/pdf")
                        .putExtra(Intent.EXTRA_STREAM, uri)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    share.clipData = ClipData.newUri(context.contentResolver, S("letter.pdf"), uri)
                    context.startActivity(Intent.createChooser(share, S("letter.pdf")))
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    error = "letter.pdf_failed"
                } finally {
                    exporting = false
                }
            }
        })
        }
    }
    if (sent != null) {
        Text(S("reminders.sent_on") + " " + displayDay(sent), style = Type.small)
    } else if (!noAmount && record.caseField("state") != "answered" && verdictMissingLine(record) == null) {
        DateAction("letter-sent-on", "reminders.sent_on", "reminders.mark_sent", core.today()) {
            val saved = core.saveReminder(workspaceId, record.caseField("id"), ReminderEdit.Sent, it)
            error = if (saved) null else "reminders.save_failed"
        }
    }
    if (copied) Text(S("letter.copied"), style = Type.small)
    error?.let { ErrorLine(S(it)) }
    // The one orange button of this sheet, last.
    if (letter != null && filled != null && !noAmount) {
        Pinned {
            ActionButton(S("letter.share"), enabled = ready, icon = "ios_share", onClick = {
                export("letter.share_failed") {
                    val share = Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_SUBJECT, letter.subject)
                        .putExtra(Intent.EXTRA_TEXT, letter.body)
                    context.startActivity(Intent.createChooser(share, S("letter.share")))
                }
            })
        }
    }
}

