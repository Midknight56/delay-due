package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject

/** Reads files from shared/ (the app's assets, or the repo folder in tests). */
object Shared {
    @Volatile var reader: (String) -> String = { error("Shared.reader is not set") }

    private val cache = java.util.concurrent.ConcurrentHashMap<String, JsonElement>()

    fun element(path: String): JsonElement = cache.getOrPut(path) { Json.parseToJsonElement(reader(path)) }
    fun json(path: String): JsonObject = element(path).jsonObject

    internal fun joinedTable(shell: String, app: String, kind: String): JsonObject =
        cache.getOrPut("$shell+$app") { joinTables(json(shell), json(app), kind) }.jsonObject

    fun text(path: String): String = reader(path)

    /** Names in a shared/ folder (files and subfolders). Set beside [reader]; empty until set. */
    @Volatile var lister: (String) -> List<String> = { emptyList() }

    /** Binary shared files. Set beside [reader]. */
    @Volatile var bytesReader: (String) -> ByteArray = { error("Shared.bytesReader is not set") }

    fun bytes(path: String): ByteArray = bytesReader(path)

    fun clear() = cache.clear()
}

internal fun joinTables(shell: JsonObject, app: JsonObject, kind: String): JsonObject {
    for (key in app.keys) require(key !in shell) { "Duplicate $kind: $key" }
    return JsonObject(shell + app)
}
