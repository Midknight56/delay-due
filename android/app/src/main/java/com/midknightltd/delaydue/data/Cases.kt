package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.hybridkit.core.Ids
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

internal val caseDefaults get() = Shared.json("tables/case_defaults.json")
private val draftFields get() = caseDefaults.getValue("draft").jsonObject

internal fun JsonObject.caseField(name: String) = getValue(name).jsonPrimitive.content

internal fun JsonObject.flightField(name: String): String? =
    caseField(name).takeUnless { it == draftFields.caseField(name) }

internal fun Workspace.cases(): List<JsonObject> = domainRecords.entries
    .filter { (path, _) -> path.startsWith("cases/") && '/' !in path.substringAfter('/') }
    .map { it.value }
    .sortedWith(compareByDescending<JsonObject> { it.caseField("created_at") }.thenBy { it.caseField("id") })

internal fun Core.createCase(workspaceId: String): String? {
    val id = Ids.ulid(env.clock)
    val stamp = JsonPrimitive(now())
    val record = JsonObject(draftFields + mapOf(
        "id" to JsonPrimitive(id),
        "created_at" to stamp,
        "updated_at" to stamp,
    ))
    return id.takeIf { recordDomainChange("cases/$id", record, workspaceId) }
}
