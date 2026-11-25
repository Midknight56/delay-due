package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.text.plainAnswer
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.checkTariffCards
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.ai.RunResult
import com.midknightltd.hybridkit.base.CloudState
import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.KitFailure
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.hybridkit.queue.HandlerResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

internal const val TARIFF_FEATURE = "f5_cards"
internal const val TARIFF_SCHEMA = "ai/f5_cards.schema.json"

private fun tariffPrompt(text: String, paged: Boolean): String {
    val source = if (!paged) text else text.split('\u000C').mapIndexed { index, page ->
        "[Page ${index + 1}]\n$page"
    }.joinToString("\n\n")
    return Shared.text("prompts/f5_cards.txt").trimEnd().replaceFirst("{text}", source)
}
private fun tariffPath(workspaceId: String, id: String) = "work/tariffs/$workspaceId/$id"

internal fun Workspace.tariffCards() =
    domainRecords.filterKeys { it.startsWith("cards/") && it.count { char -> char == '/' } == 1 }.values

internal fun Core.canQueueTariff(): Boolean = cloudOpen() || (!online && consent.cloudHelpOn &&
    consent.adult == "yes" && consent.currentCountry in cloudCountries && config.cloudState(true) == CloudState.NOT_CHECKED)

private suspend fun Core.askBeforeCloud(payload: Payload): Decision =
    whatGoesUp.presenter?.present(payload) ?: Decision.NOT_NOW

internal suspend fun Core.queueTariff(file: TariffFile): Boolean {
    val workspaceId = workspace.value.record?.id ?: return false
    if (file.text.isBlank() || file.text.length > maxTariffChars || file.sourceName.isBlank()) return false
    val payload = Payload(TARIFF_FEATURE, tariffPrompt(file.text, file.paged))
    whatGoesUp.deny.assertClean(payload)
    val decision = askBeforeCloud(payload)
    if (decision != Decision.SEND || !canQueueTariff() || workspace.value.record?.id != workspaceId) return false
    val id = newId()
    val path = tariffPath(workspaceId, id)
    val body = buildJsonObject {
        put("text", file.text)
        put("source", file.sourceName)
        put("paged", file.paged)
    }
    if (runCatching { env.store.putFile(path, body.toString().encodeToByteArray()) }.isFailure) return false
    registerTariffJobs()
    try {
        queue.enqueue(TARIFF_FEATURE, payloadRef = path, id = id, approved = true)
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        env.store.deleteFile(path)
        return false
    }
    if (online && cloudOpen()) env.scope.launch { queue.runDue(true) }
    return true
}

internal fun Core.registerTariffJobs() {
    queue.register(TARIFF_FEATURE) { job, _ ->
        val workspaceId = workspace.value.record?.id
        if (!job.approved || workspaceId == null) return@register HandlerResult.Fail("bad_request")
        val path = tariffPath(workspaceId, job.id)
        if (job.payloadRef != path) return@register HandlerResult.Fail("bad_request")
        val body = runCatching {
            Json.parseToJsonElement(env.store.getFile(path)?.decodeToString().orEmpty()).jsonObject
        }.getOrNull() ?: return@register HandlerResult.Fail("bad_request")
        val text = body.optionalText("text") ?: return@register HandlerResult.Fail("bad_request")
        val source = body.optionalText("source") ?: return@register HandlerResult.Fail("bad_request")
        if (!online || !cloudOpen()) return@register HandlerResult.Retry(KitFailure(FailureKind.OFFLINE))
        val paged = body["paged"]?.jsonPrimitive?.booleanOrNull ?: return@register HandlerResult.Fail("bad_request")
        val prompt = tariffPrompt(text, paged)
        val payload = Payload(TARIFF_FEATURE, prompt)
        try {
            whatGoesUp.deny.assertClean(payload)
        } catch (_: PersonalDataLeak) {
            return@register HandlerResult.Fail("personal")
        }
        val result = router.text(TARIFF_FEATURE, KitPrompt(prompt))
        if (result is RunResult.Failed) return@register HandlerResult.Retry(result.failure)
        val answer = runCatching { Json.parseToJsonElement((result as RunResult.Ok).reply.value).jsonObject }
            .getOrNull() ?: return@register HandlerResult.Fail("bad_output")
        if (!SchemaGuard { Shared.text("schemas/$it") }.check(TARIFF_SCHEMA, answer).ok) {
            return@register HandlerResult.Fail("bad_output")
        }
        if (workspace.value.record?.id != workspaceId || !cloudOpen()) return@register HandlerResult.Fail("bad_request")
        // The topic is the model's own words, shown as a label: its markdown marks go. The quote must stay the tariff's words.
        val plain = JsonObject(answer + ("cards" to JsonArray(answer.getValue("cards").jsonArray.map { card ->
            val row = card.jsonObject
            val topic = row["topic"] as? JsonPrimitive
            if (topic == null || !topic.isString) row else JsonObject(row + ("topic" to JsonPrimitive(plainAnswer(topic.content))))
        })))
        val (cards, dropped) = checkTariffCards(text, plain, paged)
        val rows = cards.mapIndexed { index, card ->
            val id = "${job.id}-$index"
            "cards/$id" to JsonObject(card + mapOf("id" to JsonPrimitive(id), "source_name" to JsonPrimitive(source)))
        }.toMap()
        val fresh = rows.keys - workspace.value.domainRecords.keys
        if (fresh.isNotEmpty() && !save({ current ->
            if (current.record?.id != workspaceId) null
            else current.copy(domainRecords = rows.filterKeys { it in fresh } + current.domainRecords)
        }, *fresh.toTypedArray())) return@register HandlerResult.Fail("write_failed")
        whatGoesUp.recordSent(payload)
        HandlerResult.Done("${cards.size}:$dropped")
    }
}
