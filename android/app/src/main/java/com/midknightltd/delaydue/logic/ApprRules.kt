package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

internal object ApprRules {
    val pack get() = Shared.json("rules/ca-appr.json")
    val rows get() = pack.getValue("rules").jsonArray.map { it.jsonObject }

    val compensationArticle get() = pack.getValue("compensation_article").jsonPrimitive.content

    fun quotes(row: JsonObject): List<String> {
        val quote = row.getValue("quote")
        return if (quote is JsonArray) quote.map { it.jsonPrimitive.content } else listOf(quote.jsonPrimitive.content)
    }

    fun rule(id: String): Rule {
        val row = rows.firstOrNull { it["id"]?.jsonPrimitive?.contentOrNull == id }
            ?: error("Missing APPR rule: $id")
        return Rule(row.getValue("section").jsonPrimitive.content, row.getValue("value"))
    }

    data class Rule(val section: String, val value: JsonElement)
}
