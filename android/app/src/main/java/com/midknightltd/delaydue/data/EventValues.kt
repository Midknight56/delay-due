package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.hybridkit.ai.RunRecord
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

internal fun eventsTable(): JsonObject =
    Shared.joinedTable("tables/events.json", "tables/events.domain.json", "event name")

/** The fixed list of values for an event parameter, if it has one. */
private fun allowed(event: String, param: String): Set<String> =
    (eventsTable()[event]?.jsonObject?.get(param) as? JsonArray)
        ?.map { it.jsonPrimitive.content }?.toSet().orEmpty()

/** A reason as the events table names it, or "unknown". Free text never reaches telemetry. */
internal fun reasonValue(event: String, raw: String?): String =
    if (raw != null && raw in allowed(event, "reason")) raw else "unknown"

/** A model answer the checks refused (check_reject). */
internal fun Core.logReject(r: RunRecord) {
    val reason = r.rejectReason ?: return
    telemetry.log("check_reject", mapOf("feature" to featureCode(r.feature), "reason" to reasonValue("check_reject", reason)))
}
