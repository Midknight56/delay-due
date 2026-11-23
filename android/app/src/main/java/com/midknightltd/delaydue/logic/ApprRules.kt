package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

internal object ApprRules {
    private val pack get() = Shared.json("rules/ca-appr.json")

    val compensationArticle get() = pack.getValue("compensation_article").jsonPrimitive.content

    fun rule(id: String): Rule {
        val row = pack.getValue("rules").jsonArray
            .map { it.jsonObject }
            .firstOrNull { it["id"]?.jsonPrimitive?.contentOrNull == id }
            ?: error("Missing APPR rule: $id")
        return Rule(row.getValue("section").jsonPrimitive.content, row.getValue("value"))
    }

    data class Rule(val section: String, val value: JsonElement)
}
