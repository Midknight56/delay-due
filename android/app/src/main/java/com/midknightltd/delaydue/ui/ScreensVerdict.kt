package com.midknightltd.delaydue.ui

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.semantics.text
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.border
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.logic.ApprRules
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.hybridkit.queue.JobStatus
import java.text.NumberFormat
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.serialization.json.*

private fun money(amount: Int) = "$" + NumberFormat.getIntegerInstance(Locale.CANADA).format(amount)
private val day = DateTimeFormatter.ofPattern("MMM d, uuuu", Locale.ENGLISH)

internal fun verdictMissingLine(record: JsonObject): String? {
    val fields = record.missingVerdictFields().map { S("verdict.missing_$it") }
    val list = when (fields.size) {
        0 -> return null
        1 -> fields.single()
        2 -> fields.joinToString(" and ")
        else -> fields.dropLast(1).joinToString(", ") + ", and " + fields.last()
    }
    return S("verdict.missing", "fields" to list)
}

internal fun verdictAmount(verdict: CaseVerdict): String? {
    val values = verdict.amount?.amounts ?: return null
    return when (values.size) {
        0 -> S("verdict.zero", "section" to ApprRules.compensationArticle)
        1 -> money(values[0])
        else -> S("verdict.both", "large" to money(values[0]), "small" to money(values[1]))
    }
}

private fun classWords(reason: String) = S("verdict.class_$reason")

@Composable
private fun ReadWords(read: JsonObject, label: String? = null) {
    if (label != null) Text(label, style = Type.bodyBold)
    val reason = read.caseField("class")
    Text(if (reason == "not_stated") S("verdict.no_reason")
        else S("verdict.says", "quote" to read.caseField("quote"), "reason" to classWords(reason)), style = Type.body)
}

@Composable
internal fun VerdictSheet(core: Core, workspace: String, record: JsonObject, requestReview: () -> Unit) {
    var why by remember { mutableStateOf(false) }
    val missing = verdictMissingLine(record)
    if (missing != null) {
        CardBox { Text(missing, style = Type.body) }
        QuietButton(S("verdict.why"), onClick = { why = !why })
        if (why) VerdictRules()
        return
    }
    val verdict = caseVerdict(record)
    val id = record.caseField("id")
    val amount = verdict.amount
    val reason = verdict.reason
    val deadline = verdict.deadline
    val minutes = verdict.minutes
    val pack = Shared.json("rules/ca-appr.json")
    var changing by remember { mutableStateOf(false) }
    val jobs by core.env.jobStore.observe().collectAsState(initial = emptyList())
    val job = jobs.filter { it.kind == SECOND_READER && it.target == "$workspace/$id" }.maxByOrNull { it.createdAt }
    val waiting = job?.status in waitingReaderStates
    val classSection = reason?.let { pack.getValue("classes").jsonObject[it] as? JsonObject }?.caseText("section")
    val sections = listOfNotNull(classSection, amount?.section, deadline?.let { ApprRules.rule("claim_limit").section }).distinct()
    // The verdict as a ticket: the facts on top, a torn line, then the amount in large figures on the stub.
    // "Claim by {date}": the words before the date become the ticket's label, the date its value (same words).
    val claimWords = S("verdict.claim", "date" to "\u0001").split("\u0001")
    PassCard(modifier = Modifier.testTag("verdict-ticket"), top = {
        if (minutes != null) Text(if (minutes >= 0) S("verdict.late", "hours" to minutes / 60, "minutes" to minutes % 60)
            else S("verdict.early", "minutes" to -minutes), style = Type.flight)
        amount?.amounts?.singleOrNull()?.let {
            Text(S("verdict.pays", "section" to ApprRules.compensationArticle, "amount" to money(it)), style = Type.body)
        }
        if (amount != null && amount.amounts.isNotEmpty() && record.caseField("told_days_before") == "unsure") {
            Text(amount.reason.substringAfterLast('\n'), style = Type.body)
        }
        // Screen readers hear the whole sentence, as before; the eye sees a label over the date.
        if (deadline != null) Column(Modifier.clearAndSetSemantics {
            text = AnnotatedString(S("verdict.claim", "date" to LocalDate.parse(deadline.date).format(day)))
        }) {
            Text(claimWords.first().trim().uppercase(Locale.ENGLISH), style = Type.passLabel)
            Text(LocalDate.parse(deadline.date).format(day) + claimWords.getOrElse(1) { "" }, style = Type.money.copy(fontWeight = FontWeight.Bold))
        }
        if (deadline?.leapDayAdjusted == true) Text(S("verdict.leap"), style = Type.small)
        if (sections.isNotEmpty()) Text(S("verdict.sections", "sections" to sections.joinToString()), style = Type.small)
    }, stub = {
        Text(S("verdict.compensation").uppercase(Locale.ENGLISH), style = Type.passLabel,
            modifier = Modifier.clearAndSetSemantics { text = AnnotatedString(S("verdict.compensation")) })
        Text(verdictAmount(verdict) ?: S("verdict.pending"), style = if (verdictAmount(verdict)?.startsWith("$") == true) Type.big else Type.heading)
    })
    val chosen = record.caseText("chosen_class")
    val device = record.caseRead("device_read")
    val cloud = record.caseRead("cloud_read")
    val differs = verdict.comparison == "differ" && device != null && cloud != null
    if (verdict.comparison == "agree") ChipView(S("verdict.agree"), ChipKind.Device)
    val read = verdict.read
    val notice = record.caseField("notice_text").isNotEmpty()
    val gate by core.gate.state.collectAsState()
    val checkFailed = gate is com.midknightltd.hybridkit.gate.GateState.CheckFailed
    if (differs) {
        Text(S("verdict.differ"), style = Type.heading)
        ReadWords(device, S("verdict.device"))
        ReadWords(cloud, S("verdict.cloud"))
        if (chosen != null) Text(S("verdict.your_choice", "reason" to classWords(chosen)), style = Type.body)
    } else if (read != null) ReadWords(read)
    else if (!checkFailed || reason != null || !notice) Text(when {
        reason == "not_stated" || !notice && reason == null -> S("verdict.no_reason")
        reason == null && core.cannotReadHere() -> S(core.cannotReadKey())
        reason == null -> S("verdict.cannot_tell")
        else -> S("verdict.your_choice", "reason" to classWords(reason))
    }, style = Type.body)
    if (read == null && reason == null && notice &&
        (checkFailed || gate is com.midknightltd.hybridkit.gate.GateState.CanDownload || gate is com.midknightltd.hybridkit.gate.GateState.DownloadFailed)) {
        ReadModelNotice(core, gate)
    }
    val pick = changing || differs && chosen == null || notice && reason == null && !differs
    if (pick) {
        Text(S("verdict.choose"), style = Type.bodyBold)
        val choices = if (differs && !changing) listOf(device.caseField("class"), cloud.caseField("class")).distinct() else caseClasses
        for (choice in choices) ActionButton(S("verdict.pick_$choice"), primary = false, onClick = {
            core.updateCase(workspace, id) { old ->
                if (old["notice_text"] == record["notice_text"]) JsonObject(old + ("chosen_class" to JsonPrimitive(choice))) else null
            }
            changing = false
        })
    }
    // Why and Change answer side by side as outlined buttons, then Second reader full width (the board's layout).
    ButtonGroup(if (pick) 1 else 2) { cell ->
        ActionButton(S("verdict.why"), onClick = { why = !why }, modifier = cell, kind = ActionKind.Second)
        if (!pick) ActionButton(S("verdict.change"), onClick = { changing = true }, modifier = cell, kind = ActionKind.Second)
    }
    if (notice && cloud == null && core.secondReaderEnabled()) ActionButton(S("verdict.second"), onClick = requestReview,
        kind = ActionKind.Second, enabled = !waiting, icon = if (waiting) "cloud_off" else null)
    if (waiting) ChipView(S("verdict.waiting"), ChipKind.Waiting)
    if (job?.status == JobStatus.FAILED && cloud == null && job.lastError != "declined") Text(S("verdict.second_failed"), style = Type.small)
    if (why) VerdictRules(amount?.amounts?.singleOrNull())
}

/** The rule rows. The row whose amount this case is paid is boxed in green and ticked; the others stay quiet. */
@Composable
private fun VerdictRules(paid: Int? = null) {
    for (rule in ApprRules.rows) {
        val applies = paid != null && (rule["value"] as? JsonObject)?.caseText("amount")?.toIntOrNull() == paid
        val shape = RoundedCornerShape(Tokens.corner)
        Column(
            Modifier.fillMaxWidth().then(if (applies) Modifier.border(2.dp, Tokens.p.ok, shape).padding(Tokens.inner) else Modifier)
                .testTag(if (applies) "rule-applies" else "rule"),
            verticalArrangement = Arrangement.spacedBy(Tokens.inner),
        ) {
            ChipView(S("verdict.rule", "section" to rule.caseField("section")), ChipKind.Edge, icon = if (applies) "check_circle" else null)
            ApprRules.quotes(rule).forEach { Text(it, style = Type.small) }
        }
    }
}
