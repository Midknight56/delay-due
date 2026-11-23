package com.midknightltd.delaydue.ui

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.TARIFF_FEATURE
import com.midknightltd.delaydue.data.TariffFile
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.queueTariff
import com.midknightltd.delaydue.data.readTariffFile
import com.midknightltd.delaydue.data.tariffCards
import com.midknightltd.delaydue.logic.ApprRules
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.jsonPrimitive

@Composable
internal fun RulePackScreen(core: Core, nav: NavState) {
    val workspace by core.workspace.collectAsState()
    val jobs by core.env.jobStore.observe().collectAsState(initial = emptyList())
    val workspaceId = workspace.record?.id
    val job = jobs.filter { it.kind == TARIFF_FEATURE && it.payloadRef?.startsWith("work/tariffs/$workspaceId/") == true }
        .maxByOrNull { it.createdAt }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val pack = remember { ApprRules.pack }
    val rules = remember { ApprRules.rows }
    var file by remember(workspaceId) { mutableStateOf<TariffFile?>(null) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val fallbackName = S("pack.file")
    val pickFile = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null && !busy) {
            busy = true
            scope.launch {
                try {
                    file = withContext(Dispatchers.IO) {
                        runCatching { readTariffFile(context, uri, fallbackName) }.getOrNull()
                    }
                    error = if (file == null) "pack.bad_file" else null
                } finally { busy = false }
            }
        }
    }
    ScreenFrame(title = S("pack.title"), onBack = { nav.back() }) {
        CardBox {
            Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                Text(pack.caseField("name"), style = Type.heading, modifier = Modifier.semantics { heading() })
                Text(S("pack.version", "version" to pack.caseField("version")), style = Type.small)
            }
        }
        ActionButton(S("pack.load"), enabled = !busy, onClick = { pickFile.launch(arrayOf("application/pdf", "text/plain")) })
        file?.let { selected ->
            Text(selected.sourceName, style = Type.small)
            ActionButton(S("pack.review"), enabled = !busy && workspaceId != null, onClick = {
                busy = true
                error = null
                scope.launch {
                    try {
                        if (core.queueTariff(selected)) file = null
                    } finally { busy = false }
                }
            })
        }
        error?.let { ErrorLine(S(it)) }
        when (job?.status) {
            JobStatus.WAITING, JobStatus.WAITING_QUOTA, JobStatus.RUNNING -> Text(S("pack.queued"), style = Type.body)
            JobStatus.BLOCKED, JobStatus.FAILED -> ErrorLine(S("pack.failed"))
            JobStatus.DONE -> {
                val kept = job.result?.substringBefore(':')?.toIntOrNull()
                val dropped = job.result?.substringAfter(':')?.toIntOrNull() ?: 0
                if (dropped > 0) Text(S(if (dropped == 1) "pack.dropped_one" else "pack.dropped_many",
                    "n" to dropped.toString()), style = Type.body)
                if (kept == 0) Text(S("pack.no_cards"), style = Type.body)
            }
            else -> Unit
        }
        val cards = workspace.tariffCards()
        if (cards.isNotEmpty()) SectionTitle(S("pack.cards"))
        cards.forEach { card ->
            ActionButton(card.caseField("topic"), onClick = { nav.to(Screen.TariffCard(card.caseField("id"))) })
        }
        for (row in rules) CardBox(modifier = Modifier.testTag("rule-source")) {
            Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                Text(S("pack.section", "section" to row.caseField("section")), style = Type.heading,
                    modifier = Modifier.semantics { heading() })
                val raw = row.getValue("quote")
                val quotes = if (raw is JsonArray) raw.map { it.jsonPrimitive.content } else listOf(raw.jsonPrimitive.content)
                quotes.forEach { Text(it, style = Type.body) }
                val source = row.caseField("source")
                Text(source, style = Type.small, color = Tokens.p.focus,
                    modifier = Modifier.heightIn(min = Tokens.touch).clickable(role = Role.Button) {
                        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(source))) }
                    })
                Text(S("pack.read_date", "date" to displayDay(row.caseField("read_date"))), style = Type.small)
            }
        }
    }
}
