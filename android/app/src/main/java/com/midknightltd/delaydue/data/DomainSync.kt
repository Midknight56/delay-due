package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.delaydue.logic.Shared
import kotlinx.serialization.json.*

fun interface DerivedFields {
    /** The key is relative to the workspace. The shell saves only the configured derived fields from the result. */
    fun fill(key: String, record: JsonObject, rows: Map<String, JsonObject>): JsonObject
}

internal class DomainSync private constructor() {
    data class Collection(val schema: String, val parents: Set<String>, val derived: Set<String>)
    data class Target(val id: String, val workspace: String, val kind: String, val collection: Collection? = null)

    private val pattern = Regex(Shared.json("schemas/local/change.schema.json")
        .getValue("properties").jsonObject.getValue("path").jsonObject.getValue("pattern").jsonPrimitive.content)
    private val privateFields = names(Shared.element("tables/device_only.json"))

    fun storedPersonalValues(records: Iterable<JsonObject>): List<String> {
        if (privateFields.isEmpty()) return emptyList()
        val values = mutableSetOf<String>()
        fun addString(item: JsonElement) {
            if (item is JsonPrimitive && item.isString) {
                val text = item.content.trim()
                if (text.length >= 2) values.add(text)
            }
        }
        fun collect(value: JsonElement) {
            when (value) {
                is JsonObject -> for ((name, field) in value) {
                    if (name in privateFields) {
                        if (field is JsonArray) field.forEach(::addString) else addString(field)
                    }
                    collect(field)
                }
                is JsonArray -> value.forEach(::collect)
                else -> Unit
            }
        }
        records.forEach(::collect)
        return values.toList()
    }

    private val guard = SchemaGuard { Shared.text("schemas/$it") }
    private val table = Shared.json("tables/collections.domain.json").mapValues { (kind, raw) ->
        require(kind.matches(Regex("[a-z][a-z_]{0,31}")) && kind != "workspace" && kind != "jobs") {
            "Invalid app collection: $kind"
        }
        val entry = raw.jsonObject
        val schema = entry.getValue("schema").jsonPrimitive
        require(schema.isString && schema.content.matches(Regex("""(?:[\w-]+/)*[\w.-]+\.schema\.json""")))
        val parents = entry["parent"]?.let { names(it).also { set -> require(set.isNotEmpty()) } }.orEmpty()
        val derived = entry["derived"]?.let(::names).orEmpty()
        require(derived.none { it in privateFields }) { "Derived field is device-only: $kind" }
        Collection(schema.content, parents, derived)
    }

    init {
        for ((kind, config) in table) for (parent in config.parents) {
            require(table[parent]?.parents?.isEmpty() == true) { "Invalid parent $parent for $kind" }
        }
    }

    fun roots() = table.filterValues { it.parents.isEmpty() }.keys
    fun children(parent: String) = table.filterValues { parent in it.parents }.keys

    fun target(path: String): Target? {
        val parts = path.split('/')
        if (parts.size < 4 || parts[0] != "users" || parts[1].isEmpty()) return null
        if (!pattern.matches(parts.drop(2).joinToString("/"))) return null
        val workspace = parts.take(4).joinToString("/")
        if (parts.size == 4) return Target(parts[3], workspace, "workspace")
        val top = parts[4]
        if (top == "jobs") return Target(parts[5], workspace, top)
        if (table[top]?.parents?.isEmpty() != true) return null
        val kind = parts.getOrElse(6) { top }
        val config = table[kind] ?: return null
        if (parts.size == 8 && top !in config.parents) return null
        return Target(parts.last(), workspace, kind, config)
    }

    private fun stripPrivate(field: JsonElement): JsonElement = when (field) {
        is JsonObject -> JsonObject((field - privateFields).mapValues { stripPrivate(it.value) })
        is JsonArray -> JsonArray(field.map(::stripPrivate))
        else -> field
    }

    fun body(target: Target, record: JsonObject): JsonObject {
        val safe = if (target.kind == "cases") cleanCaseNotice(record) else record
        val clean = if (privateFields.isEmpty()) safe else stripPrivate(safe).jsonObject
        val derived = target.collection?.derived.orEmpty()
        return if (derived.isEmpty()) clean else JsonObject(clean + derived.associateWith { JsonNull })
    }

    fun allows(target: Target, record: JsonObject): Boolean {
        if (record["id"] != JsonPrimitive(target.id)) return false
        if (privateFields.isNotEmpty() && stripPrivate(record) != record) return false
        val config = target.collection ?: return true
        return config.derived.all { record[it] == JsonNull } && guard.check(config.schema, record).ok
    }

    fun fill(key: String, record: JsonObject, local: JsonObject?, rows: Map<String, JsonObject>, hook: DerivedFields?): JsonObject {
        val merged = JsonObject(record + local.orEmpty().filterKeys { it in privateFields })
        if (hook == null) return merged
        val kind = key.split('/').let { it[it.size - 2] }
        val derived = table[kind]?.derived.orEmpty()
        if (derived.isEmpty()) return merged
        return JsonObject(merged + hook.fill(key, merged, rows).filterKeys { it in derived })
    }

    companion object {
        private fun names(value: JsonElement): Set<String> {
            val list = value.jsonArray.map {
                it.jsonPrimitive.also { name -> require(name.isString && name.content.isNotEmpty()) }.content
            }
            return list.toSet().also { require(it.size == list.size) }
        }

        // The resource reader changes in tests and when Android installs its asset reader.
        private var cached: Pair<(String) -> String, DomainSync>? = null
        @Synchronized fun config(): DomainSync {
            val reader = Shared.reader
            cached?.takeIf { it.first === reader }?.let { return it.second }
            return DomainSync().also { cached = reader to it }
        }
    }
}

internal suspend fun Account.readDomainChildren(workspace: String): Map<String, JsonObject>? {
    val domain = DomainSync.config()
    if (domain.target(workspace)?.kind != "workspace") return null
    val records = mutableMapOf<String, JsonObject>()

    suspend fun readLevel(parent: String, kinds: Set<String>): Boolean {
        for (kind in kinds) {
            val shelf = "$parent/$kind"
            for (id in listIds(shelf) ?: return false) {
                val path = "$shelf/$id"
                val shape = domain.target(path) ?: return false
                val value = read(path)?.takeIf { domain.allows(shape, it) } ?: return false
                records[path.removePrefix("$workspace/")] = value
                if (!readLevel(path, domain.children(kind))) return false
            }
        }
        return true
    }

    return records.takeIf { readLevel(workspace, domain.roots()) }
}
