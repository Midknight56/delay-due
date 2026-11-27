package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.Format
import com.midknightltd.delaydue.data.LETTER_FEATURE
import com.midknightltd.delaydue.data.SECOND_READER
import com.midknightltd.delaydue.logic.bytesText
import java.text.NumberFormat
import java.util.Locale
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.longOrNull

internal fun upRequestText(feature: String, text: String, sent: Boolean = false): String {
    if (feature == SECOND_READER) {
        val marker = "\nText:\n"
        val start = text.indexOf(marker)
        if (start == -1) return S("up.reader_unavailable")
        val intro = S(if (sent) "up.reader_history" else "up.reader_request")
        return intro + "\n\n" + text.substring(start + marker.length).trimEnd()
    }
    if (feature != LETTER_FEATURE) return text

    // Match the current and earlier letter prompts stored in request history.
    val marker = " Use only these facts: "
    val start = text.indexOf(marker)
    if (start == -1) return text
    val end = text.lastIndexOf(". Keep the slots ")
    val facts = if (start >= 0 && end >= start + marker.length) {
        runCatching { Json.parseToJsonElement(text.substring(start + marker.length, end)) }.getOrNull() as? JsonObject
    } else null
    if (facts == null) return S("up.claim_unavailable")

    fun value(key: String) = (facts[key] as? JsonPrimitive)?.contentOrNull
    val rulePack = Regex(""" The rules are the (.+)\.$""").find(text.substring(0, start))?.groupValues?.get(1)
    val amount = (facts["amount"] as? JsonPrimitive)?.longOrNull?.let {
        "$" + NumberFormat.getIntegerInstance(Locale.CANADA).format(it)
    }
    val sections = (facts["sections"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
    val rows = listOf(
        "up.claim_pack" to rulePack,
        "up.claim_flight" to value("flight_no"),
        "up.claim_date" to value("date"),
        "up.claim_minutes" to value("delay_minutes"),
        "up.claim_reason" to value("class"),
        "up.claim_quote" to value("quote"),
        "up.claim_amount" to amount,
        "up.claim_sections" to sections?.joinToString(", "),
    )
    return buildString {
        appendLine(S(if (sent) "up.claim_history" else "up.claim_request"))
        appendLine()
        rows.filterNot { it.second.isNullOrEmpty() }.forEach { (label, value) ->
            appendLine(S(label) + ": " + value)
        }
    }.trimEnd()
}

/**
 * S21 What goes up, read only: what this install sent to the cloud (the kit's payload log, last 50) with byte totals,
 * and what workspace sync sends. [ask] opens the two cloud questions first (from More, Cloud help).
 */
@Composable
fun ScreensWhatGoesUp(
    core: Core,
    onBack: () -> Unit,
    ask: Boolean = false,
) {
    val ws by core.workspace.collectAsState()
    var tab by remember { mutableStateOf("model") }
    var asking by remember { mutableStateOf(ask) }
    val log = remember(ws) { core.whatGoesUp.log.entries().reversed() }
    val sent = remember(ws) { core.whatGoesUp.log.sentBytes() }

    ScreenFrame(
        title = S("up.title"),
        onBack = onBack,
        backLabel = S("common.back"),
    ) {
        Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            // Opened from More's Continue: the last Continue goes back to More, as web does (go('more')).
            if (asking) CardBox { CloudQuestions(core) { asking = false; if (ask) onBack() } }

            ChoiceRow(
                label = S("up.title"),
                options = listOf("model" to S("up.tab_model"), "sync" to S("up.tab_sync")),
                selected = tab,
                onSelect = { tab = it },
            )

            if (tab == "model") {
                CardBox {
                    Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                        Text(text = S("up.sent_total", "n" to bytesText(sent)), style = AppType.money, color = AppTheme.pal.text, modifier = Modifier.testTag("up-sent"))
                        Text(text = S("up.content_size"), style = AppType.small, color = AppTheme.pal.secondText)
                    }
                }
                log.forEach { e ->
                    CardBox {
                        Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                            AdaptiveTableRow(featureWords(e.feature), bytesText(e.bytes.toLong()), AppType.money,
                                AppTheme.pal.secondText, numeric = true, stackedValueLabel = S("up.size"))
                            Text(text = Format.clock(e.at), style = AppType.small, color = AppTheme.pal.secondText)
                            Text(text = upRequestText(e.feature, e.text, sent = true),
                                style = AppType.small, color = AppTheme.pal.text,
                                maxLines = if (e.feature == LETTER_FEATURE) Int.MAX_VALUE else 6)
                        }
                    }
                }
            } else {
                CardBox {
                    Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                        Text(text = S("up.sync_evidence"), style = AppType.body, color = AppTheme.pal.text)
                        Text(
                            text = S("up.sync_workspaces", "n" to if (ws.record == null) 0 else 1),
                            style = AppType.body,
                            color = AppTheme.pal.text,
                        )
                    }
                }
            }
        }
    }
}
