package com.midknightltd.delaydue.ui

import com.midknightltd.delaydue.logic.Shared
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Words on screen from the shell and app string tables.
 * Supports {name|one|many} template forms and variable expansion.
 */
object S {
    private val appStrings: JsonObject
        get() = Shared.json("tables/strings.domain.en.json")
    private val shared: JsonObject
        get() = Shared.joinedTable("tables/strings.en.json", "tables/strings.domain.en.json", "string key")

    fun nameHint(): String = pickNameHint(shared)

    fun tourCopy(card: Int, hasModel: Boolean = false, title: Boolean = false): String {
        val appKey = "app.tour.$card.${if (title) "title" else "line"}"
        if (title) return appStrings[appKey]?.jsonPrimitive?.content ?: invoke("tour.$card.title")
        if (card == 2) {
            val specific = "app.tour.2.${if (hasModel) "line_model" else "line_none"}"
            appStrings[specific]?.jsonPrimitive?.content?.let { return it }
            appStrings["app.tour.2.line"]?.jsonPrimitive?.content?.let { return it }
            return invoke(if (hasModel) "tour.2.line_model" else "tour.2.line_none")
        }
        return appStrings[appKey]?.jsonPrimitive?.content ?: invoke("tour.$card.line")
    }

    operator fun invoke(key: String, vararg args: Pair<String, Any?>): String {
        var text = fillForms(shared[key]?.jsonPrimitive?.content ?: key, args.toMap())
        for ((name, value) in args) {
            text = text.replace("{$name}", value?.toString() ?: "")
        }
        return text
    }

    private val formRegex = Regex("""\{(\w+)\|([^|{}]*)\|([^|{}]*)\}""")

    fun fillForms(text: String, args: Map<String, Any?>): String = formRegex.replace(text) { m ->
        val (name, one, many) = m.destructured
        if (!args.containsKey(name)) m.value
        else if (args[name]?.toString()?.trim()?.toDoubleOrNull() == 1.0) one else many
    }
}

internal fun pickNameHint(table: JsonObject): String =
    table["workspace_name_hint"]?.jsonPrimitive?.content?.takeIf { it.isNotEmpty() }
        ?: table["setup.name_hint"]?.jsonPrimitive?.content.orEmpty()
