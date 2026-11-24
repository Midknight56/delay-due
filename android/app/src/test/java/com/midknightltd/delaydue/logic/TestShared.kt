package com.midknightltd.delaydue.logic

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject

/** Points the shared reader at the repo's shared/ folder (Gradle sets shared.dir). */
object TestShared {
    val dir: File = File(System.getProperty("shared.dir") ?: "../../shared")

    fun install() {
        Shared.reader = { path -> File(dir, path).readText(Charsets.UTF_8) }
        Shared.bytesReader = { path -> File(dir, path).readBytes() }
        Shared.lister = { path -> File(dir, path).list()?.sorted().orEmpty() }
    }

    fun fixture(name: String): JsonObject =
        Json.parseToJsonElement(File(dir, "fixtures/$name").readText(Charsets.UTF_8)).jsonObject

    fun cases(fx: JsonObject, key: String): List<JsonObject> = fx.getValue(key).jsonArray.map { it.jsonObject }

    private val shellWorkspaceFields by lazy {
        val schema = Json.parseToJsonElement(File(dir, "schemas/workspace.schema.json").readText()).jsonObject
        schema.getValue("properties").jsonObject.keys
    }

    fun workspaceFields(sample: File = File(dir, "fixtures/workspace_fields.sample.json")): JsonObject {
        if (!sample.exists()) return JsonObject(emptyMap())
        val fields = Json.parseToJsonElement(sample.readText(Charsets.UTF_8)).jsonObject
        for (field in fields.keys) {
            require(field !in shellWorkspaceFields) { "Workspace sample field overlaps a shell field: $field" }
        }
        return fields
    }

    fun workspaceFixture(record: JsonObject): JsonObject = JsonObject(workspaceFields() + record)
}
