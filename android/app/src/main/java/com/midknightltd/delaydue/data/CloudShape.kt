package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.joinTables
import com.midknightltd.hybridkit.guard.GuardResult
import com.midknightltd.hybridkit.guard.SchemaGuard
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

object CloudShape {
    val TIME_KEYS = setOf("created_at", "updated_at", "next_try_at")
    private const val WORKSPACE_SCHEMA = "workspace.schema.json"
    private const val APP_FIELDS_SCHEMA = "workspace_fields.schema.json"

    private val guard by lazy {
        SchemaGuard { path -> Shared.text("schemas/$path") }
    }

    fun schemaFor(kind: String): String = when (kind) {
        "workspace" -> WORKSPACE_SCHEMA
        "job" -> "job.schema.json"
        else -> error("no schema for $kind")
    }

    sealed interface Result {
        data class Ok(val data: JsonObject) : Result
        data class Bad(val problems: List<String>) : Result
    }

    fun shape(kind: String, raw: JsonObject): Result {
        val file = schemaFor(kind)
        if (file == WORKSPACE_SCHEMA) {
            val schema = joinedWorkspaceSchema()
            val workspaceGuard = SchemaGuard { path ->
                if (path == WORKSPACE_SCHEMA) schema.toString() else Shared.json("schemas/$path").toString()
            }
            return checked(raw, workspaceGuard.check(file, raw))
        }

        val schemaObj = Shared.json("schemas/$file")
        val props = schemaObj["properties"]?.jsonObject?.keys ?: emptySet()
        val required = schemaObj["required"]?.jsonArray?.map { it.jsonPrimitive.content } ?: emptyList()

        val map = mutableMapOf<String, JsonElement>()
        for ((k, v) in raw) {
            if (k in props) map[k] = v
        }
        for (req in required) {
            if (!map.containsKey(req)) {
                map[req] = JsonNull
            }
        }
        val o = JsonObject(map)
        return checked(o, guard.check(file, o))
    }

    private fun joinedWorkspaceSchema(): JsonObject {
        val shell = Shared.json("schemas/$WORKSPACE_SCHEMA")
        val app = Shared.json("schemas/$APP_FIELDS_SCHEMA")
        val shellProperties = shell["properties"]?.jsonObject ?: JsonObject(emptyMap())
        val appProperties = app["properties"]?.jsonObject?.keys.orEmpty().associateWith { key ->
            // Keep references in each app field relative to the file where the field was defined.
            val pointer = key.replace("~", "~0").replace("/", "~1")
            JsonObject(mapOf("\$ref" to JsonPrimitive("$APP_FIELDS_SCHEMA#/properties/$pointer")))
        }
        val required = shell["required"]?.jsonArray.orEmpty() + app["required"]?.jsonArray.orEmpty()
        return JsonObject(shell + mapOf(
            "properties" to joinTables(shellProperties, JsonObject(appProperties), "workspace field"),
            "required" to JsonArray(required),
            "additionalProperties" to JsonPrimitive(false),
        ))
    }

    private fun checked(data: JsonObject, check: GuardResult): Result =
        if (check.ok) Result.Ok(data) else Result.Bad(check.errors.map { "${it.path}: ${it.word} ${it.message}" })
}
