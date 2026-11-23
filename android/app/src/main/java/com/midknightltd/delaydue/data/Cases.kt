package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.hybridkit.core.Ids
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

internal val caseDefaults get() = Shared.json("tables/case_defaults.json")
private val draftFields get() = caseDefaults.getValue("draft").jsonObject
internal fun draftCaseField(name: String) = draftFields.caseField(name)

internal fun JsonObject.caseField(name: String) = getValue(name).jsonPrimitive.content

internal fun JsonObject.flightField(name: String): String? =
    caseText(name)?.takeUnless { it.isBlank() || it == draftFields.caseField(name) }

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

internal fun Core.updateCase(workspaceId: String, id: String, edit: (JsonObject) -> JsonObject?): JsonObject? {
    val path = "cases/$id"
    var result: JsonObject? = null
    val saved = save({ workspace ->
        if (workspace.record?.id != workspaceId) return@save null
        val current = workspace.domainRecords[path] ?: return@save null
        val changed = cleanCaseNotice(edit(current) ?: return@save null)
        val state = changed.caseField("state")
        val nextState = if (state != "draft" && state != "verdict") state
            else if (caseVerdict(changed).amount != null) "verdict" else "draft"
        val record = JsonObject(changed + mapOf(
            "state" to JsonPrimitive(nextState),
            "updated_at" to JsonPrimitive(now()),
            "revision" to JsonPrimitive(current.caseField("revision").toInt() + 1),
        ))
        result = record
        workspace.copy(domainRecords = workspace.domainRecords + (path to record))
    }, path)
    return result.takeIf { saved }
}
