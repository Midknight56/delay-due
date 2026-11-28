package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.Format
import com.midknightltd.delaydue.data.logged
import com.midknightltd.hybridkit.ledger.FeatureCounts
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.launch

private fun stateKey(s: JobStatus) = when (s) {
    JobStatus.WAITING, JobStatus.WAITING_QUOTA -> "ledger.waiting"
    JobStatus.RUNNING -> "common.reading"
    JobStatus.DONE -> "common.done"
    JobStatus.FAILED -> "ledger.failed"
    JobStatus.BLOCKED -> "ledger.blocked"
    JobStatus.SUPERSEDED -> "common.done"
}

private data class LedgerSummary(
    val counts: List<FeatureCounts> = emptyList(),
    val hasUnsourcedAnswer: Boolean = false,
)

/** S22 Ledger: per feature counts (device, cloud, waiting, rejected) from the run ledger, then the jobs. */
@Composable
fun ScreensLedger(
    core: Core,
    onBack: () -> Unit,
) {
    val qc by core.queue.counts.collectAsState()
    val online by core.env.signal.online.collectAsState()
    val jobs by core.env.jobStore.observe().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    val featureIds = core.router.featureIds().toList()
    val summary by produceState(LedgerSummary(), qc, jobs, featureIds) {
        val waiting = jobs.filter { it.status == JobStatus.WAITING || it.status == JobStatus.WAITING_QUOTA || it.status == JobStatus.RUNNING }
            .groupingBy { it.kind }.eachCount()
        value = LedgerSummary(
            counts = core.ledger.counts(featureIds, waiting),
            hasUnsourcedAnswer = core.env.ledgerStore.all().any { it.ok && it.side == null },
        )
    }
    ScreenFrame(
        title = S("ledger.title"),
        onBack = onBack,
        backLabel = S("common.back"),
    ) {
        Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            featureIds.forEach { id ->
                val c = summary.counts.firstOrNull { it.feature == id }
                CardBox(modifier = Modifier.testTag("ledger-$id")) {
                    Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(text = featureWords(id), style = AppType.title, color = AppTheme.pal.text)
                        // A FlowRow: at the largest font the four counts take two rows instead of breaking words.
                        FlowRow(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            CountCell(count = c?.onDevice ?: 0, label = S("ledger.device"), tag = "ledger-$id-device")
                            CountCell(count = c?.inCloud ?: 0, label = S("ledger.cloud"), tag = "ledger-$id-cloud")
                            CountCell(count = c?.waiting ?: 0, label = S("ledger.waiting"), tag = "ledger-$id-waiting")
                            CountCell(count = c?.rejected ?: 0, label = S("ledger.rejected"), tag = "ledger-$id-rejected")
                        }
                    }
                }
            }
            if (summary.hasUnsourcedAnswer) {
                Text(text = S("ledger.unreported"), style = AppType.small, color = AppTheme.pal.secondText)
            }

            SectionTitle(S("ledger.jobs"))
            val sorted = jobs.sortedByDescending { it.createdAt }
            if (sorted.isEmpty()) {
                Text(text = S("ledger.none"), style = AppType.body, color = AppTheme.pal.secondText)
            }
            sorted.forEach { job ->
                val title = if (job.kind in featureIds) featureWords(job.kind) else S("ledger.task")
                JobCard(core, job, title, online,
                    onTryNow = { scope.launch {
                        core.logged("job_action", mapOf("action" to "retry", "kind" to "task"), { _: Unit -> "success" }) {
                            core.queue.runNow(job.id)
                            core.queue.runDue(online)
                        }
                    } },
                    onCancel = { scope.launch {
                        core.logged("job_action", mapOf("action" to "cancel", "kind" to "task"), { _: Unit -> "success" }) {
                            core.queue.remove(job.id)
                        }
                    } },
                )
            }
        }
    }
}

@Composable
private fun JobCard(core: Core, j: CloudJob, title: String, online: Boolean, onTryNow: () -> Unit, onCancel: () -> Unit) {
    val here = j.deviceId == null || j.deviceId == core.env.deviceId
    val now = core.env.clock.nowMs()
    val early = j.nextTryAt > now
    val waiting = j.status == JobStatus.WAITING || j.status == JobStatus.WAITING_QUOTA
    CardBox(modifier = Modifier.testTag("job-${j.status.name.lowercase()}")) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.inner), verticalAlignment = Alignment.CenterVertically) {
                Text(text = title, style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.weight(1f))
                ChipView(text = S(stateKey(j.status)), kind = ChipKind.Plain)
            }
            if (j.nextTryAt > 0 && j.status != JobStatus.DONE && early) {
                Text(text = S("ledger.next_try", "time" to Format.clock(j.nextTryAt)), style = AppType.small, color = AppTheme.pal.secondText)
            }
            j.lastError?.let { e ->
                val words = when (e) {
                    "rate_limited" -> S("wait.cloud", "time" to Format.clock(if (j.nextTryAt > 0) j.nextTryAt else now))
                    "offline" -> S("wait.signal")
                    else -> S("err.cloud_refused")
                }
                Text(text = words, style = AppType.small, color = AppTheme.pal.error)
            }
            // R10: the app closed mid send; it may have reached the cloud.
            if (j.status == JobStatus.FAILED && j.uncertain) Text(text = S("job.uncertain"), style = AppType.small, color = AppTheme.pal.error, modifier = Modifier.testTag("job-uncertain"))
            if (!here && j.status != JobStatus.DONE) Text(text = S("ledger.on_phone"), style = AppType.small, color = AppTheme.pal.secondText)
            if (here) {
                Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    // A blocked job (sign in again) has no wait time: Try now runs it again once access is back.
                    if (((waiting && !early) || j.status == JobStatus.BLOCKED) && online) ActionButton(text = S("ledger.try_now"), primary = false, onClick = onTryNow)
                    if (waiting) ActionButton(text = S("common.cancel"), primary = false, onClick = onCancel)
                    if (j.status == JobStatus.FAILED) ActionButton(text = S("ledger.retry"), primary = false, onClick = onTryNow)
                }
            }
        }
    }
}

@Composable
private fun CountCell(count: Int, label: String, tag: String) {
    // The end gap keeps two labels apart when the counts wrap at a large font.
    Column(modifier = Modifier.padding(end = Tokens.inner), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(text = count.toString(), style = AppType.money, color = AppTheme.pal.text, modifier = Modifier.testTag(tag), softWrap = false)
        Text(text = label, style = AppType.small, color = AppTheme.pal.secondText)
    }
}
