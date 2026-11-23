package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.parseDay
import com.midknightltd.hybridkit.core.Ids
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive

internal fun JsonObject.optionalText(name: String) = this[name]?.jsonPrimitive?.contentOrNull

internal fun Workspace.evidence(caseId: String): List<JsonObject> =
    domainRecords.filterKeys { it.startsWith("cases/$caseId/events/") }.values
        .sortedWith(compareByDescending<JsonObject> { it.caseField("at") }.thenByDescending { it.caseField("id") })

internal fun Core.addEvidence(workspaceId: String, caseId: String, day: String, text: String, photo: ByteArray? = null): Boolean {
    val note = text.trim()
    if (parseDay(day) == null || note.isEmpty() && photo == null) return false
    val id = Ids.ulid(env.clock)
    val path = "cases/$caseId/events/$id"
    val photoId = photo?.let { "work/evidence/$workspaceId/$id" }
    if (photoId != null && runCatching { env.store.putFile(photoId, photo) }.isFailure) return false
    val fields = mapOf(
        "id" to JsonPrimitive(id), "case_id" to JsonPrimitive(caseId), "at" to JsonPrimitive("${day}T00:00:00.000Z"),
        "kind" to JsonPrimitive(if (photo == null) "note" else "photo"), "text" to JsonPrimitive(note),
    )
    val event = JsonObject(if (photoId == null) fields else fields + ("photo_local_id" to JsonPrimitive(photoId)))
    val saved = save({ current ->
        if (current.record?.id != workspaceId || "cases/$caseId" !in current.domainRecords) null
        else current.copy(domainRecords = current.domainRecords + (path to event))
    }, path)
    if (!saved && photoId != null) env.store.deleteFile(photoId)
    return saved
}

internal fun Core.evidencePhoto(event: JsonObject): ByteArray? {
    val workspaceId = workspace.value.record?.id ?: return null
    val expected = "work/evidence/$workspaceId/${event.caseField("id")}"
    return if (event.optionalText("photo_local_id") == expected) env.store.getFile(expected) else null
}
