package com.midknightltd.delaydue.data

import android.graphics.Bitmap
import android.graphics.Color
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.hybridkit.ai.*
import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.KitFailure
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.SalvageResult
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.hybridkit.queue.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.*

internal const val NOTICE_REASON = "notice_reason"
internal const val SECOND_READER = "second_reader"
internal const val BOOKING_PASTE = "booking_paste"
internal const val NOTICE_PHOTO = "notice_photo"

private const val REASON_SCHEMA = "ai/f1b_reason.schema.json"
private const val BOOKING_SCHEMA = "ai/f2_booking.schema.json"
private const val NOTICE_SCHEMA = "ai/f1a_notice.schema.json"

private val uncheckedLine = Regex("""^[\t\p{Zs}]*(?:\[[\t\p{Zs}]*\]|[\u2610\u25A1])[^\n]*""", RegexOption.MULTILINE)

internal fun Core.registerCaseReaders() {
    val models = { config.models("cloud_models_light") }
    router.register(Feature(NOTICE_REASON, Mode.PREFER_ON_DEVICE, models, deviceAnswerTokens = 256, deviceSalvage = true))
    router.register(Feature(BOOKING_PASTE, Mode.ONLY_ON_DEVICE, models, deviceAnswerTokens = 256, deviceSalvage = true))
    router.register(Feature(NOTICE_PHOTO, Mode.ONLY_ON_DEVICE, models, deviceAnswerTokens = 1024))
    router.register(Feature(SECOND_READER, Mode.ONLY_IN_CLOUD, models, stepDownOnQuota = false))
    // The build spec names no "do not ask again" for any feature, and F4 (second reader) is queued: every feature asks
    // each time, so a saved yes can never send a queued job without the sheet.
    whatGoesUp.canRememberFor = { false }
    whatGoesUp.account = { (env.account.state.value as? com.midknightltd.hybridkit.base.SignInState.SignedIn)?.uid }
    queue.register(SECOND_READER) { job, model -> runSecondReader(job, model) }
}

internal fun Core.secondReaderEnabled() = env.configValue("second_reader_enabled") != "false"

private fun Core.readerInput(record: JsonObject): Pair<String, KitPrompt> {
    val limit = env.configValue("notice_max_chars")?.toIntOrNull()?.takeIf { it > 0 } ?: 2000
    val text = scrubNotice(record.caseField("notice_text"), record).take(limit.coerceAtMost(2000)).trim()
    val pack = Shared.json("rules/ca-appr.json")
    val instructions = Regex("""\{pack\.(control_examples|safety_examples|outside_examples)\}""")
        .replace(Shared.text("prompts/f1b_reason.txt")) { hit ->
            pack.getValue(hit.groupValues[1]).jsonArray.joinToString("; ") { it.jsonObject.caseField("text") }
        }
    return text to KitPrompt("Answer with a JSON object with class and quote fields.\n\n" +
        instructions.replace("{notice_text}", text))
}

private fun Core.reason(raw: String, text: String, originalNotice: String? = null): JsonObject? {
    val parsed = guard.shape(REASON_SCHEMA, raw) ?: return null
    val answer = if (originalNotice != null && router.feature(NOTICE_REASON).deviceSalvage) {
        (guard.salvageDeviceAnswer(REASON_SCHEMA, parsed) as? SalvageResult.Ok)?.value as? JsonObject
    } else (parsed as? JsonObject)?.takeIf { guard.check(REASON_SCHEMA, it).ok }
    if (answer == null) return null
    val suppliedQuote = answer.caseField("quote")
    val quote = if (originalNotice != null) restoreNoticeQuote(suppliedQuote, text, originalNotice) else suppliedQuote
    if (!quoteFits(answer.caseField("class"), quote, text)) return null
    // Keep a quote if it also occurs outside the unchecked options.
    if (quote.isNotEmpty() && uncheckedLine.split(text).none { quote in it }) {
        return buildJsonObject {
            put("class", "not_stated")
            put("quote", "")
        }
    }
    return JsonObject(answer + ("quote" to JsonPrimitive(quote)))
}

private fun Core.stampedRead(answer: JsonObject, reply: ModelReply<String>) = JsonObject(answer + mapOf(
    "side" to JsonPrimitive(if (reply.side == Side.DEVICE) "device" else "cloud"),
    "model" to JsonPrimitive((reply.cloudModel ?: reply.deviceModelName ?: "device").take(80)),
    "at" to JsonPrimitive(now()),
))

internal suspend fun Core.confirmNotice(workspace: String, id: String, raw: String): Boolean {
    val saved = updateCase(workspace, id) { current ->
        val text = scrubNotice(raw.take(4000), current)
        // The same words again keep the class picked by hand; new words need a new pick.
        val chosen = current["chosen_class"].takeIf { text == current.caseText("notice_text") } ?: JsonNull
        JsonObject(current + mapOf(
            "notice_text" to JsonPrimitive(text),
            "device_read" to JsonNull, "cloud_read" to JsonNull, "chosen_class" to chosen,
        ))
    } ?: return false
    val latest = this.workspace.value.takeIf { it.record?.id == workspace }?.domainRecords?.get("cases/$id")
    if (latest == null || latest["notice_text"] != saved["notice_text"] || latest.missingVerdictFields().isNotEmpty()) return true
    val (text, prompt) = readerInput(saved)
    if (text.isBlank()) return true
    // No on device model (most judges' phones): with Cloud help on, the cloud reader starts now; What goes up asks first.
    // It runs in the app's scope: the Words screen closes when the sheet opens, and its own scope would cancel the ask.
    if (!deviceReady) {
        if (cloudOpen() && secondReaderEnabled()) env.scope.launch { requestSecond(workspace, latest) }
        return true
    }
    val answer = router.checked(NOTICE_REASON, prompt,
        call = { input, _ -> router.text(NOTICE_REASON, input, Side.DEVICE) },
        check = { rawAnswer -> if (reason(rawAnswer, text, raw.take(4000)) == null) "Use one listed class and copy the quote exactly." else null },
    )
    val reply = answer.reply ?: return true
    if (reply.side != Side.DEVICE) return true
    val read = reason(reply.value, text, raw.take(4000)) ?: return true
    updateCase(workspace, id) { latest ->
        if (latest["notice_text"] != saved["notice_text"] || latest.caseRead("device_read") != null ||
            latest.missingVerdictFields().isNotEmpty()) null
        else JsonObject(latest + ("device_read" to stampedRead(read, reply)))
    }
    return true
}

internal suspend fun Core.readBooking(
    text: String,
    onTimeout: () -> Unit = {},
    onOmitted: (List<String>) -> Unit = {},
): JsonObject? {
    val source = text.take(2000)
    val result = router.text(BOOKING_PASTE, KitPrompt(
        "Copy only fields present as JSON: flight_no, date (departure date, YYYY-MM-DD), sched_arrival (with offset), booking_ref, names (an array of strings). Leave missing fields empty.\n\n" + source,
    ), Side.DEVICE)
    if (result is RunResult.Failed && result.failure.kind == FailureKind.TIMEOUT) onTimeout()
    if (result !is RunResult.Ok || result.reply.side != Side.DEVICE) return null
    val repaired = guard.salvageDeviceText(BOOKING_SCHEMA, result.reply.value, lineLabels = emptyMap())
        as? SalvageResult.Ok ?: return null
    val answer = repaired.value as? JsonObject ?: return null
    val checked = checkBookingFields(answer, source, repaired.leftOut.map { it.path.substringAfter('/').substringBefore('/') })
    onOmitted(checked.leftOut)
    return checked.fields.takeIf { it.isNotEmpty() }
}

internal suspend fun Core.readNoticePhoto(bitmap: Bitmap): String? {
    val limits = Shared.json("tables/notice_photo.json")
    val range = limits.getValue("minimum_channel_range").jsonPrimitive.int
    if (!withContext(Dispatchers.Default) { hasNoticePhotoContrast(bitmap, range) }) return null
    // Give a short notice 15 seconds, including retries, so the user can get back to typing.
    val result = withTimeoutOrNull(limits.getValue("device_timeout_ms").jsonPrimitive.long) {
        router.text(NOTICE_PHOTO, KitPrompt(
            "Copy the visible text in the notice into the JSON field \"text\", character for character and in reading order. Preserve case, punctuation, spelling mistakes, and line breaks. Check look-alike characters against the image: keep O and 0 distinct, and keep lowercase l, uppercase I, and 1 distinct. Keep those distinctions even in flight numbers, gate numbers, and times. Do not correct, normalize, or guess. Omit unreadable characters. Add nothing.",
            image = bitmap, imageBytes = bitmap.byteCount,
        ), Side.DEVICE)
    } as? RunResult.Ok ?: return null
    val answer = guard.shape(NOTICE_SCHEMA, result.reply.value) as? JsonObject ?: return null
    return answer.caseText("text")?.trim()?.takeIf {
        it.isNotEmpty() && result.reply.side == Side.DEVICE && guard.check(NOTICE_SCHEMA, answer).ok
    }
}

private fun hasNoticePhotoContrast(bitmap: Bitmap, range: Int): Boolean {
    val row = IntArray(bitmap.width)
    val low = IntArray(3) { 255 }
    val high = IntArray(3)
    for (y in 0 until bitmap.height) {
        bitmap.getPixels(row, 0, bitmap.width, 0, y, bitmap.width, 1)
        for (pixel in row) {
            val alpha = Color.alpha(pixel)
            for (c in 0..2) {
                val raw = (pixel shr (16 - 8 * c)) and 255
                // Match the visible colour of transparent pixels on a white page.
                val channel = 255 - ((255 - raw) * alpha + 127) / 255
                low[c] = minOf(low[c], channel)
                high[c] = maxOf(high[c], channel)
                if (high[c] - low[c] >= range) return true
            }
        }
    }
    return false
}

internal suspend fun Core.requestSecond(workspace: String, record: JsonObject) {
    if (record.missingVerdictFields().isNotEmpty()) return
    val id = record.caseField("id")
    val target = "$workspace/$id"
    if (!secondReaderEnabled() || env.jobStore.all().any { it.target == target && it.status in waitingReaderStates }) return
    val (text, _) = readerInput(record)
    if (text.isBlank()) return
    val connected = online
    val approved = connected && reviewSecond(workspace, id, text) is HandlerResult.Done
    if (connected && !approved) return
    val latest = this.workspace.value.takeIf { it.record?.id == workspace }?.domainRecords?.get("cases/$id")
    if (latest == null || latest["notice_text"] != record["notice_text"] || latest.missingVerdictFields().isNotEmpty()) return
    queue.enqueue(SECOND_READER, payload = text, target = target, approved = approved)
    queue.runDue(online)
}

private suspend fun Core.askBeforeCloud(payload: Payload): Boolean = try {
    whatGoesUp.ask(payload) == Decision.SEND
} catch (_: PersonalDataLeak) {
    false
}

private suspend fun Core.runSecondReader(job: CloudJob, model: String): HandlerResult {
    val target = job.target ?: return HandlerResult.Fail("stale_notice")
    val (workspaceId, id) = target.split('/', limit = 2).takeIf { it.size == 2 } ?: return HandlerResult.Fail("stale_notice")
    return reviewSecond(workspaceId, id, job.payload, model)
}

private suspend fun Core.reviewSecond(workspaceId: String, id: String, expected: String?, model: String? = null): HandlerResult {
    fun current() = workspace.value.takeIf { it.record?.id == workspaceId }?.domainRecords?.get("cases/$id")
    val record = current() ?: return HandlerResult.Fail("stale_notice")
    if (record.missingVerdictFields().isNotEmpty()) return HandlerResult.Fail("stale_notice")
    val (text, prompt) = readerInput(record)
    if (!secondReaderEnabled() || text.isBlank() || text != expected) return HandlerResult.Fail("stale_notice")
    if (model != null && !cloudOpen()) return HandlerResult.Retry(KitFailure(FailureKind.CLOUD_OFF))
    if (!askBeforeCloud(Payload(SECOND_READER, prompt.text))) return HandlerResult.Fail("declined")
    val latest = current() ?: return HandlerResult.Fail("stale_notice")
    if (latest.missingVerdictFields().isNotEmpty() || readerInput(latest).second.text != prompt.text) {
        return HandlerResult.Fail("stale_notice")
    }
    if (model == null) return if (cloudOpen()) HandlerResult.Done() else HandlerResult.Fail("declined")
    router.register(Feature(SECOND_READER, Mode.ONLY_IN_CLOUD, { listOf(model) }, stepDownOnQuota = false,
        answerSchema = Shared.text("schemas/$REASON_SCHEMA")))
    return when (val result = router.text(SECOND_READER, prompt, Side.CLOUD)) {
        is RunResult.Failed -> HandlerResult.Retry(result.failure)
        is RunResult.Ok -> {
            val read = reason(result.reply.value, text)?.takeIf { result.reply.side == Side.CLOUD }
                ?: return HandlerResult.Fail("quote")
            val cloud = stampedRead(read, result.reply)
            val saved = updateCase(workspaceId, id) { existing ->
                if (record["notice_text"] != existing["notice_text"] || existing.missingVerdictFields().isNotEmpty()) {
                    return@updateCase null
                }
                val differ = existing.caseRead("cloud_read") == null &&
                    existing.caseRead("device_read")?.caseText("class")?.let { it != cloud.caseField("class") } == true
                JsonObject(existing + mapOf(
                    "cloud_read" to cloud,
                    "chosen_class" to if (differ) JsonNull else existing.getValue("chosen_class"),
                ))
            }
            if (saved != null) HandlerResult.Done() else HandlerResult.Fail("stale_notice")
        }
    }
}

internal val waitingReaderStates = setOf(JobStatus.WAITING, JobStatus.WAITING_QUOTA, JobStatus.RUNNING, JobStatus.BLOCKED)

internal suspend fun Core.reviewPendingSecondReaders() {
    for (job in env.jobStore.all()) {
        if (!online || !secondReaderEnabled()) return
        if (job.kind != SECOND_READER || job.approved || job.status != JobStatus.WAITING) continue
        val target = job.target?.split('/', limit = 2) ?: continue
        if (target.size != 2) continue
        val (workspaceId, id) = target
        if (workspace.value.record?.id != workspaceId) continue
        val approved = reviewSecond(workspaceId, id, job.payload) is HandlerResult.Done
        if (workspace.value.record?.id != workspaceId || env.jobStore.all().none { it == job }) continue
        if (approved) env.jobStore.put(job.copy(approved = true))
        else queue.remove(job.id)
    }
}

internal fun Core.startSecondReaderRetries() {
    env.scope.launch {
        combine(env.jobStore.observe(), env.signal.online, privateData) { jobs, connected, _ ->
            jobs.filter { it.kind == SECOND_READER && it.approved &&
                (it.status == JobStatus.WAITING || it.status == JobStatus.WAITING_QUOTA) }
                .minOfOrNull { it.nextTryAt }?.takeIf { connected && cloudOpen() }
        }.distinctUntilChanged().collectLatest { due ->
            if (due != null) {
                delay((due - env.clock.nowMs()).coerceAtLeast(1))
                env.scope.launch { queue.runDue(online) }
            }
        }
    }
}

/** A notice reason cannot be read here: no on device model and Cloud help closed. */
internal fun Core.cannotReadHere(): Boolean = !deviceReady && !cloudOpen()

/** Why it cannot be read here: Cloud help off, or on but closed (no settings check yet, offline, not allowed). */
internal fun Core.cannotReadKey(): String = if (consent.cloudHelpOn) "verdict.cloud_closed" else "verdict.no_model"
