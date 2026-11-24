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

internal fun scrubNotice(text: String, record: JsonObject): String {
    val names = (record["passenger_names"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
    val values = (names + listOfNotNull(record.caseText("booking_ref"))).map(::normalized).filter(String::isNotEmpty)
    val lookup = (values + values.flatMap { it.split(' ').filter { word -> word.length >= 2 } }).distinct()
    val deny = DenyList(privateRules + lookup.map { DenyRule("private field", Regex(Regex.escape(it), RegexOption.IGNORE_CASE)) })
    return text.split(lineBreak).filter { line ->
        val scan = normalized(line)
        deny.findings(Payload("notice_reason", scan)).isEmpty() &&
            capsCode.findAll(scan).all { it.value in capsWords } && codeRules.none { (pattern, allow) ->
            pattern.findAll(scan).any { match -> allow.none { it.matches(match.value) } }
        }
    }
        .joinToString("\n").trim()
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
