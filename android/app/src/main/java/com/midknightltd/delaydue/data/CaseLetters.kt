package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.ApprRules
import com.midknightltd.delaydue.logic.LetterDraft
import com.midknightltd.delaydue.logic.LetterSlots
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.checkRead
import com.midknightltd.delaydue.logic.fillLetter
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.ai.RunResult
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.text.plainAnswer
import java.text.NumberFormat
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.put

internal const val LETTER_FEATURE = "f6_letter"
internal const val LETTER_SCHEMA = "ai/f6_letter.schema.json"

internal fun letterFacts(record: JsonObject): JsonObject {
    val verdict = caseVerdict(record)
    val read = verdict.read
    val quote = read?.caseText("quote")?.let { scrubNotice(it, record) }?.takeIf {
        it.isNotEmpty() && checkRead(read.caseField("class"), it, scrubNotice(record.caseField("notice_text"), record)).ok
    }
    return buildJsonObject {
        put("flight_no", record.caseText("flight_no"))
        put("date", record.caseText("incident_date"))
        put("delay_minutes", verdict.minutes?.let(::JsonPrimitive) ?: JsonNull)
        put("class", verdict.reason?.let { reason ->
            val key = if (reason == "control") "letter.class_control" else "verdict.class_$reason"
            Shared.json("tables/strings.domain.en.json").caseText(key)
        })
        put("quote", quote)
        put("amount", verdict.amount?.amounts?.singleOrNull()?.let(::JsonPrimitive) ?: JsonNull)
        put("sections", JsonArray(listOfNotNull(verdict.amount?.section?.let(::JsonPrimitive))))
    }
}

internal fun fillCaseLetter(record: JsonObject, draft: LetterDraft?) = fillLetter(draft, letterSlots(record))

/** The Verdict says no amount (the class pays nothing), so no letter asks for one. */
internal fun JsonObject.letterHasNoAmount() = caseVerdict(this).amount?.amounts?.isEmpty() == true

private fun letterSlots(record: JsonObject): LetterSlots {
    val amount = caseVerdict(record).amount
    val names = (record["passenger_names"] as? JsonArray).orEmpty()
        .mapNotNull { (it as? JsonPrimitive)?.contentOrNull?.trim()?.takeIf(String::isNotEmpty) }
    return LetterSlots(
        name = names.joinToString(", "),
        booking = record.caseText("booking_ref")?.trim(),
        amount = amount?.amounts?.singleOrNull()?.let { "$" + NumberFormat.getIntegerInstance(Locale.CANADA).format(it) },
        section = amount?.section,
    )
}

internal fun LetterDraft.hasLetterSlots() = (subject + body).any { it == '{' || it == '}' }

internal fun LetterDraft.canExportLetter() = subject.isNotBlank() && body.isNotBlank() && !hasLetterSlots()

private val wordDash = Regex("""\p{L}\s*[\u2010-\u2015-]\s*\p{L}""")
private const val tokenEdge = """(?:[\p{L}\p{M}\p{N}]|\{\{[A-Z]+\}\})"""
private const val dashChar = """[\u2010-\u2015-]"""
private const val space = """[\p{Z}\s\uFEFF]"""
private val spacedDash = Regex("($tokenEdge)(?:$space+$dashChar$space*|$dashChar$space+)(?=$tokenEdge)")
private val templateDash = Regex("""(\p{L}|\{\{[A-Z]+\}\})\s*([\u2010-\u2015-])\s*(?=\p{L}|\{\{[A-Z]+\}\})""")
private val knownSlot = Regex(
    """\{\{(NAME|BOOKING|AMOUNT|SECTION)\}\}|\{(NAME|BOOKING|AMOUNT|SECTION)\}|\[(NAME|BOOKING|AMOUNT|SECTION)\]""",
    RegexOption.IGNORE_CASE,
)
private val bracketedSlot = Regex("""\[[A-Z][A-Z0-9_]*\]""")

// A fact's own name (such as flight_no) copied into the letter.
private val factName = Regex("""\b[A-Za-z]+_[A-Za-z_]+\b""")
private const val classWord = "(?:control|safety|outside)"
private const val codeStart = """(?<![\p{L}\p{M}\p{N}_])"""
private const val codeEnd = """(?![\p{L}\p{M}\p{N}_])"""
private val classCode = Regex(
    listOf(
        "not_stated",
        """$codeStart$classWord\s+class$codeEnd""",
        """${codeStart}class(?:\s+|\s*:\s*)$classWord$codeEnd""",
        """\(\s*$classWord\s*\)""",
        """\[\s*$classWord\s*\]""",
        """\{\s*$classWord\s*\}""",
        """'\s*$classWord\s*'""",
        "\"\\s*$classWord\\s*\"",
        """‘\s*$classWord\s*’""",
        """“\s*$classWord\s*”""",
    ).joinToString("|"),
    RegexOption.IGNORE_CASE,
)

private fun cleanLetterText(text: String): String = plainAnswer(text)
    .replace(knownSlot) { match ->
        val name = match.groupValues.drop(1).first { it.isNotEmpty() }
        "{{${name.uppercase(Locale.ROOT)}}}"
    }
    .replace(spacedDash, "\$1, ")
    .replace(templateDash) { match ->
        val (left, dash) = match.destructured
        left + if (dash.single() in '\u2013'..'\u2015') ", " else " "
    }

private fun Core.rejectLetter(reason: String): Nothing? {
    telemetry.log("check_reject", mapOf("feature" to LETTER_FEATURE, "reason" to reason))
    return null
}

private fun Core.checkedLetter(text: String): LetterDraft? {
    val row = guard.shape(LETTER_SCHEMA, text) as? JsonObject ?: return rejectLetter("schema")
    if (!guard.check(LETTER_SCHEMA, row).ok) return rejectLetter("schema")
    val draft = LetterDraft(cleanLetterText(row.caseField("subject")), cleanLetterText(row.caseField("body")))
    val filled = fillLetter(draft, LetterSlots("Name", "Booking", "Amount", "Section"))
    val checked = LetterDraft(filled.subject, filled.body)
    val words = checked.subject + "\n" + checked.body
    return when {
        checked.subject.isBlank() || checked.body.isBlank() -> rejectLetter("empty")
        checked.hasLetterSlots() || bracketedSlot.containsMatchIn(words) -> rejectLetter("unknown_slot")
        !filled.canExport -> rejectLetter("missing_slot")
        wordDash.containsMatchIn(words) || factName.containsMatchIn(words) ||
            classCode.containsMatchIn(checked.subject) || classCode.containsMatchIn(checked.body) -> rejectLetter("forbidden")
        else -> draft
    }
}

internal data class WrittenLetter(val draft: LetterDraft?, val short: Boolean, val edited: LetterDraft? = null)

private suspend fun Core.askBeforeCloud(payload: Payload): Boolean {
    whatGoesUp.deny.assertClean(payload)
    return whatGoesUp.presenter?.present(payload) == Decision.SEND
}

internal suspend fun Core.writeLetter(workspaceId: String, record: JsonObject): WrittenLetter {
    val short = WrittenLetter(null, short = true)
    val owner = workspace.value.ownerUid
    val id = record.caseField("id")
    fun canSend() = online && cloudOpen() && workspace.value.let {
        it.record?.id == workspaceId && it.ownerUid == owner && "cases/$id" in it.domainRecords
    }
    if (!canSend() || config.models("cloud_models_heavy").isEmpty()) return short
    val prompt = Shared.text("prompts/f6_letter.txt").trimEnd()
        .replaceFirst("{rulePackName}", ApprRules.pack.caseField("name"))
        .replaceFirst("{facts}", letterFacts(record).toString())
    val payload = Payload(LETTER_FEATURE, prompt)
    return try {
        if (!askBeforeCloud(payload)) return short
        repeat(2) {
            if (!canSend()) return short
            whatGoesUp.deny.assertClean(payload)
            val answer = router.text(LETTER_FEATURE, KitPrompt(prompt), Side.CLOUD) as? RunResult.Ok ?: return short
            if (!canSend()) return short
            val draft = if (answer.reply.side == Side.CLOUD) {
                whatGoesUp.recordSent(payload)
                checkedLetter(answer.reply.value)
            } else {
                rejectLetter("check_failed")
            }
            if (draft != null) return WrittenLetter(draft, short = false)
            if (answer.reply.attempts >= 2) return short
        }
        short
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        short
    }
}
