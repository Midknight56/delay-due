package com.midknightltd.delaydue.logic

data class LetterDraft(val subject: String, val body: String)

data class LetterSlots(
    val name: String? = null,
    val booking: String? = null,
    val amount: String? = null,
    val section: String? = null,
)

data class FilledLetter(
    val subject: String,
    val body: String,
    val unfilledSlots: List<String>,
    val canExport: Boolean,
)

val builtInLetter = LetterDraft(
    subject = "Compensation request for booking {{BOOKING}}",
    body = "Hello,\n\nI am requesting {{AMOUNT}} in compensation under section {{SECTION}} " +
        "of the Air Passenger Protection Regulations for the disruption to booking {{BOOKING}}.\n\nThank you,\n{{NAME}}",
)

private const val slotPattern = """\{\{([^{}\r\n]*)\}\}"""
private const val money = """(?:\b(?:CAD|USD|CA|US)[ \t]*)?\$[ \t]*(?:\d+(?:[, \u00a0\u202f]\d{3})*(?:[.,]\d+)?|[.,]\d+)(?:[ \t]*(?:CAD|USD)\b)?"""
private const val sectionNumber = """\d+(?:\.\d+)*(?:[ \t]*\([a-z0-9]+\))*"""
private const val sectionJoin = """(?:[ \t]*,[ \t]*(?:(?:and|or)[ \t]+)?|[ \t]+(?:and|or|to)[ \t]+|[ \t]*[-–][ \t]*)"""
private const val sectionLabel = """(?<![a-z0-9_])(?:subparagraphs?|paragraphs?|subsections?|sections?|ss?\.|§{1,2})[ \t\r\n\u00a0\u202f]*"""
private const val bareSection = """(?<![a-z0-9_])\d+(?:\.\d+)*(?:[ \t]*\([a-z0-9]+\))+(?![a-z0-9_])"""
private val slot = Regex(slotPattern)
private val draftParts = Regex(
    "$slotPattern|$money|$sectionLabel$sectionNumber(?:$sectionJoin$sectionNumber)*|$bareSection",
    RegexOption.IGNORE_CASE,
)

private fun stripDraftClaims(text: String): String {
    val stripped = draftParts.replace(text) { if (it.value.startsWith("{{")) it.value else "" }
    if (stripped == text) return stripped
    return stripped
        .replace(Regex("""[ \t]{2,}"""), " ")
        .replace(Regex("""^[ \t]*[.,:;]+[ \t]*""", RegexOption.MULTILINE), "")
        .replace(Regex("""([.!?])(?:[ \t]*[.!?])+(?=[ \t]*\r?$)""", RegexOption.MULTILINE), "$1")
        .trim()
}

fun fillLetter(draft: LetterDraft?, slots: LetterSlots): FilledLetter {
    val template = draft ?: builtInLetter
    val values = mapOf("NAME" to slots.name, "BOOKING" to slots.booking, "AMOUNT" to slots.amount, "SECTION" to slots.section)
    val seen = mutableSetOf<String>()
    val unfilled = linkedSetOf<String>()

    fun fill(text: String): String = slot.replace(stripDraftClaims(text)) { match ->
        val name = match.groupValues[1]
        if (name in values) seen.add(name)
        values[name]?.takeIf { it.isNotBlank() } ?: run {
            unfilled.add(name)
            match.value
        }
    }

    val subject = fill(template.subject)
    val body = fill(template.body)
    unfilled.addAll(values.keys - seen)
    for (text in listOf(subject, body)) slot.findAll(text).forEach { unfilled.add(it.groupValues[1]) }
    return FilledLetter(subject, body, unfilled.toList(), unfilled.isEmpty())
}
