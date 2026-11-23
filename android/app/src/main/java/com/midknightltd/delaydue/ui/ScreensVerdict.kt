package com.midknightltd.delaydue.ui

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
    CardBox {
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                Text(S("verdict.compensation"), style = Type.small)
                Text(verdictAmount(verdict) ?: S("verdict.pending"), style = Type.money)
            }
            val line = Tokens.p.line
            Canvas(Modifier.width(1.dp).fillMaxHeight()) {
                drawLine(line, Offset.Zero, Offset(0f, size.height), strokeWidth = 1.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())))
            }
            Column(Modifier.weight(2f), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                if (minutes != null) Text(if (minutes >= 0) S("verdict.late", "hours" to minutes / 60, "minutes" to minutes % 60)
                    else S("verdict.early", "minutes" to -minutes), style = Type.money)
                amount?.amounts?.singleOrNull()?.let {
                    Text(S("verdict.pays", "section" to ApprRules.compensationArticle, "amount" to money(it)), style = Type.body)
                }
                if (amount != null && amount.amounts.isNotEmpty() && record.caseField("told_days_before") == "unsure") {
                    Text(amount.reason.substringAfterLast('\n'), style = Type.body)
                }
                if (deadline != null) Text(S("verdict.claim", "date" to LocalDate.parse(deadline.date).format(day)), style = Type.body)
                if (deadline?.leapDayAdjusted == true) Text(S("verdict.leap"), style = Type.small)
                if (sections.isNotEmpty()) Text(S("verdict.sections", "sections" to sections.joinToString()), style = Type.small)
            }
        }
    }
    val chosen = record.caseText("chosen_class")
    val device = record.caseRead("device_read")
    val cloud = record.caseRead("cloud_read")
    val differs = verdict.comparison == "differ" && device != null && cloud != null
    if (verdict.comparison == "agree") ChipView(S("verdict.agree"), ChipKind.Device)
    val read = verdict.read
    val notice = record.caseField("notice_text").isNotEmpty()
    if (differs) {
        Text(S("verdict.differ"), style = Type.heading)
        ReadWords(device, S("verdict.device"))
        ReadWords(cloud, S("verdict.cloud"))
        if (chosen != null) Text(S("verdict.your_choice", "reason" to classWords(chosen)), style = Type.body)
    } else if (read != null) ReadWords(read)
    else Text(when {
        reason == "not_stated" || !notice && reason == null -> S("verdict.no_reason")
        reason == null -> S("verdict.cannot_tell")
        else -> S("verdict.your_choice", "reason" to classWords(reason))
    }, style = Type.body)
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
    QuietButton(S("verdict.why"), onClick = { why = !why })
    if (!pick) QuietButton(S("verdict.change"), onClick = { changing = true })
    if (notice && cloud == null && core.secondReaderEnabled()) QuietButton(S("verdict.second"), enabled = !waiting, onClick = requestReview)
    if (waiting) ChipView(S("verdict.waiting"), ChipKind.Waiting)
    if (job?.status == JobStatus.FAILED && cloud == null && job.lastError != "declined") Text(S("verdict.second_failed"), style = Type.small)
    if (why) VerdictRules()
}

@Composable
private fun VerdictRules() {
    for (value in Shared.json("rules/ca-appr.json").getValue("rules").jsonArray) {
        val rule = value.jsonObject
        Text(S("verdict.rule", "section" to rule.caseField("section")), style = Type.bodyBold)
        Text(rule.caseField("quote"), style = Type.small)
    }
}
