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
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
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
        put("class", verdict.reason)
        put("quote", quote)
        put("amount", verdict.amount?.amounts?.singleOrNull()?.let(::JsonPrimitive) ?: JsonNull)
        put("sections", JsonArray(listOfNotNull(verdict.amount?.section?.let(::JsonPrimitive))))
        put("pack_name", ApprRules.pack.caseField("name"))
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

private val openingFence = Regex("""^```(?:json)?\s*""", RegexOption.IGNORE_CASE)
private val closingFence = Regex("""\s*```$""")
private val wordDash = Regex("""\p{L}\s*[\u2010-\u2015-]\s*\p{L}""")

private fun Core.checkedLetter(text: String): LetterDraft? {
    val body = text.trim().replace(openingFence, "").replace(closingFence, "")
    val row = runCatching { Json.parseToJsonElement(body).jsonObject }.getOrNull() ?: return null
    if (!guard.check(LETTER_SCHEMA, row).ok) return null
    // The model writes markdown; the letter is plain text, so its marks go before it is checked, drawn or sent.
    val draft = LetterDraft(plainAnswer(row.caseField("subject")), plainAnswer(row.caseField("body")))
    val filled = fillLetter(draft, LetterSlots("Name", "Booking", "Amount", "Section"))
    val checked = LetterDraft(filled.subject, filled.body)
    return draft.takeIf {
        filled.canExport && checked.canExportLetter() && !wordDash.containsMatchIn(checked.subject + "\n" + checked.body)
    }
}

internal data class WrittenLetter(val draft: LetterDraft?, val short: Boolean)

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
    val prompt = Shared.text("prompts/f6_letter.txt").trimEnd().replaceFirst("{facts}", letterFacts(record).toString())
    val payload = Payload(LETTER_FEATURE, prompt)
    return try {
        if (!askBeforeCloud(payload) || !canSend()) return short
        whatGoesUp.deny.assertClean(payload)
        val answer = router.text(LETTER_FEATURE, KitPrompt(prompt), Side.CLOUD) as? RunResult.Ok ?: return short
        if (!canSend() || answer.reply.side != Side.CLOUD) return short
        whatGoesUp.recordSent(payload)
        checkedLetter(answer.reply.value)?.let { WrittenLetter(it, short = false) } ?: short
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        short
    }
}
