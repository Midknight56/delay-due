package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.checkRead
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.hybridkit.preview.DenyList
import com.midknightltd.hybridkit.preview.DenyRule
import com.midknightltd.hybridkit.preview.Payload
import java.text.Normalizer
import kotlinx.serialization.json.*

private val privateRules = listOf(
    DenyRule("email", Regex("""[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}""")),
    DenyRule("phone", Regex("""\+?\d(?:[\s.()-]*\d){9,}""")),
    DenyRule("booking label", Regex("""\b(?:booking|reservation|confirmation)\s*(?:ref(?:erence)?|code|number|id|#)|\bPNR\b""", RegexOption.IGNORE_CASE)),
    DenyRule("passenger label", Regex("""\b(?:passenger(?:\s+names?)?\s*[:#-]|(?:travell?er|full|given|first|last)\s+name\b|name\s*:)|^\s*(?:dear|hello|hi|greetings|attention|attn)\b""", RegexOption.IGNORE_CASE)),
    DenyRule("name line", Regex("""^\p{Lu}[\p{Ll}'’-]+(?: +\p{Lu}[\p{Ll}'’-]+)+(?:[,.])?$""")),
)
private val codeRules by lazy {
    Shared.element("tables/personal_codes.json").jsonArray.map {
        val rule = it.jsonObject
        Regex(rule.caseField("pattern")) to rule.getValue("allow").jsonArray.map { allowed -> Regex(allowed.jsonPrimitive.content) }
    }
}
// The shared code table matches without case (as the kit does), so it lets every 6 letter word pass. A booking code
// can be 6 capital letters, so here a 6 letter word in capitals counts as a code unless it is a common capital word.
private val capsCode = Regex("""(?<![A-Za-z0-9_])[A-Z]{6}(?![A-Za-z0-9_])""")
private val capsWords by lazy { Shared.element("tables/caps_words.json").jsonArray.map { it.jsonPrimitive.content }.toSet() }
private val lineBreak =Regex("""\r\n|[\n\r\u0085\u2028\u2029]""")
// Every Unicode white space character, written as a class: Android's regex engine rejects the inline U flag
// that desktop Java uses for this, and crashed on the first notice screen.
internal val whitespace = Regex("""[\s\u000B\u0085\p{Z}]+""")
private fun normalized(text: String) = Normalizer.normalize(text, Normalizer.Form.NFKC).replace(whitespace, " ").trim()

private val lineDeny = DenyList(privateRules)
private fun lineKept(scan: String) = lineDeny.findings(Payload("notice_reason", scan)).isEmpty() &&
    capsCode.findAll(scan).all { it.value in capsWords } && codeRules.none { (pattern, allow) ->
    pattern.findAll(scan).any { match -> allow.none { it.matches(match.value) } }
}
private val hasWord = Regex("""[\p{L}\p{N}]""")
// Separators left at the edge of a piece by a cut ("Mira Venn - Crew"); full stops and quote marks stay.
private val edgeMarks = Regex("""^[\s,;:|/‐-―-]+|[\s,;:|/‐-―-]+$""")

internal fun scrubNotice(text: String, record: JsonObject): String {
    val code = normalized(record.caseText("booking_ref").orEmpty())
    val names = (record["passenger_names"] as? JsonArray).orEmpty()
        .mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.map(::normalized).filter(String::isNotEmpty)
    val own = (listOf(code) + names + names.flatMap { it.split(' ').filter { word -> word.length >= 2 } })
        .filter(String::isNotEmpty).distinct().sortedByDescending { it.length }
    // The case's own code and name words are cut out at word ends only (a name "Al" leaves "Alpha"), and the line is
    // split at each cut. A photo copy can put the whole notice on one line; before, that line was dropped whole and
    // the reason went with it. A cut is a line break, and both readers' quotes must match the raw text (quoteFits),
    // so a quote cannot join words from both sides of a cut.
    val cut = own.takeIf { it.isNotEmpty() }?.let { words ->
        Regex("""(?<![\p{L}\p{N}])(?:""" + words.joinToString("|") { Regex.escape(it).replace(" ", """\E\s+\Q""") } +
            """)(?![\p{L}\p{N}])""", RegexOption.IGNORE_CASE)
    }
    return text.split(lineBreak).flatMap { line ->
        val scan = normalized(line)
        val pieces = cut?.split(scan)?.map { it.replace(edgeMarks, "") }?.filter { hasWord.containsMatchIn(it) } ?: listOf(scan)
        // The code inside a longer word is never cut: that line is dropped whole, as every line with it was before.
        when {
            code.isNotEmpty() && pieces.any { it.contains(code, ignoreCase = true) } -> emptyList()
            pieces == listOf(scan) -> if (lineKept(scan)) listOf(line) else emptyList()
            else -> pieces.filter(::lineKept)
        }
    }
        .joinToString("\n").trim()
}

/** A reader's answer counts only if its quote is the raw notice words, then passes the shared check. */
internal fun quoteFits(reason: String, quote: String, text: String) = text.contains(quote) && checkRead(reason, quote, text).ok

/** Restore line breaks only when the same words identify one original span. */
internal fun restoreNoticeQuote(quote: String, text: String, originalNotice: String): String {
    if (quote.isBlank() || text.contains(quote)) return quote
    val phrase = quote.trim().split(Regex("""[ \t\r\n]+"""))
        .joinToString("""[ \t\r\n]+""") { Regex.escape(it) }
    val source = lineBreak.replace(originalNotice, "\n")
    val span = Regex("(?=($phrase))").findAll(source).singleOrNull()?.groupValues?.get(1)
    return span?.takeIf { '\n' in it && text.contains(it) } ?: quote
}

internal fun cleanCaseNotice(record: JsonObject): JsonObject {
    val original = record.caseText("notice_text") ?: return record
    val text = scrubNotice(original, record)
    val clean = record.toMutableMap()
    clean["notice_text"] = JsonPrimitive(text)
    for (field in listOf("device_read", "cloud_read")) {
        val read = record.caseRead(field) ?: continue
        val quote = read.caseText("quote") ?: continue
        val reason = read.caseText("class") ?: continue
        if (scrubNotice(quote, record) != quote.trim() || !checkRead(reason, quote, text).ok) clean[field] = JsonNull
    }
    if (original != text) clean["chosen_class"] = JsonNull
    return JsonObject(clean)
}
