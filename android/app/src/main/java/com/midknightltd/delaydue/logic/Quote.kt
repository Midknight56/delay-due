package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull

data class ReadCheck(val ok: Boolean, val reason: String? = null)

private val whitespace = Regex("""\p{IsWhite_Space}+""")

private fun normalizeQuote(text: String): String =
    text.replace('‘', '\'').replace('’', '\'').replace('“', '"').replace('”', '"')
        .replace(whitespace, " ").trim(' ')

private fun containsQuote(text: String, quote: String, exact: Boolean = false): Boolean {
    val part = if (exact) quote else normalizeQuote(quote)
    return part.isNotBlank() && part in if (exact) text else normalizeQuote(text)
}

fun checkRead(reasonClass: String, quote: String?, noticeText: String): ReadCheck {
    val domain = Shared.json("schemas/domain_enums.json").getValue("\$defs").jsonObject
    val classes = domain.getValue("reason_class").jsonObject.getValue("enum").jsonArray
    if (classes.none { it.jsonPrimitive.content == reasonClass }) return ReadCheck(false, "Unknown reason class.")
    if (quote == null) return ReadCheck(false, "The quote must be text.")
    if (reasonClass == "not_stated") {
        return if (quote.isEmpty()) ReadCheck(true) else ReadCheck(false, "A not_stated read must have an empty quote.")
    }
    val normalized = normalizeQuote(quote)
    if (normalized.isEmpty()) return ReadCheck(false, "A stated reason needs a quote.")
    return if (containsQuote(noticeText, quote)) {
        ReadCheck(true)
    } else {
        ReadCheck(false, "The quote was not found in the notice.")
    }
}

internal data class TariffCards(val cards: List<JsonObject>, val dropped: Int)

internal fun checkTariffCards(text: String, answer: JsonObject, paged: Boolean = false): TariffCards {
    val pages = if (paged) text.split('\u000C') else listOf(text)
    val rows = answer.getValue("cards").jsonArray
    val cards = rows.mapNotNull {
        val row = it.jsonObject
        val topic = row.getValue("topic").jsonPrimitive.content.trim()
        val quote = row.getValue("quote").jsonPrimitive.content
        val page = row.getValue("page").jsonPrimitive.intOrNull
        val fromAnswer = page?.minus(1)?.takeIf { paged && containsQuote(pages.getOrNull(it).orEmpty(), quote, exact = true) }
        val quotedPage = fromAnswer ?: pages.indexOfFirst { containsQuote(it, quote, exact = true) }
        if (topic.isEmpty() || quotedPage < 0) null
        else JsonObject(row + mapOf("topic" to JsonPrimitive(topic),
            "page" to if (paged) JsonPrimitive(quotedPage + 1) else row.getValue("page")))
    }
    return TariffCards(cards, rows.size - cards.size)
}
