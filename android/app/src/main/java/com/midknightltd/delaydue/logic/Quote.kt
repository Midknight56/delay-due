package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

data class ReadCheck(val ok: Boolean, val reason: String? = null)

private val whitespace = Regex("""\p{IsWhite_Space}+""")

private fun normalizeQuote(text: String): String =
    text.replace('‘', '\'').replace('’', '\'').replace('“', '"').replace('”', '"')
        .replace(whitespace, " ").trim(' ')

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
    return if (normalized in normalizeQuote(noticeText)) {
        ReadCheck(true)
    } else {
        ReadCheck(false, "The quote was not found in the notice.")
    }
}
