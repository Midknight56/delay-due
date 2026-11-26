package com.midknightltd.delaydue.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.midknightltd.hybridkit.gate.GateState
import kotlinx.coroutines.launch

/** The S20 sentence for a gate state (spec A 11); the card below gives it as the reason. */
fun gateLine(g: GateState): String = when (g) {
    GateState.Checking -> S("common.reading")
    GateState.Missing -> S("gate.phone_none")
    is GateState.CheckFailed -> S("gate.check_failed")
    is GateState.CanDownload -> S("gate.downloadable")
    is GateState.Downloading -> g.percent?.let { S("gate.downloading", "pct" to it) } ?: S("gate.bar_start")
    is GateState.Ready -> S("gate.available")
    is GateState.DownloadFailed -> S("gate.error")
}

fun downloadPct(g: GateState.Downloading): Long = g.bytesTotal?.takeIf { it > 0 }?.let { g.bytesDownloaded * 100 / it } ?: 0

/** Spec A 3a, line 128: while the model downloads, a slim bar under the top bar; capture stays usable by hand. */
@Composable
fun ModelBar(gate: GateState) {
    if (gate !is GateState.Downloading) return
    Text(
        text = S("gate.bar", "pct" to downloadPct(gate)),
        style = Type.small,
        color = Tokens.p.text,
        modifier = Modifier.fillMaxWidth().background(Tokens.p.surface).padding(horizontal = Tokens.edge, vertical = 6.dp).testTag("model-bar"),
    )
}

/**
 * Spec A 3a, line 129: with no on device model, a card on the capture surface with the reason and the two ways on,
 * "Type it in" and, when online and allowed, "Use the cloud". Not while checking, downloading (the bar) or ready.
 */
@Composable
fun ModelMissingCard(gate: GateState, cloud: Boolean, onType: () -> Unit, onCloud: () -> Unit) {
    if (gate is GateState.Ready || gate is GateState.Checking || gate is GateState.Downloading) return
    CardBox(modifier = Modifier.fillMaxWidth().testTag("model-missing")) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            if (gate !is GateState.CheckFailed) Text(text = S("gate.missing"), style = Type.bodyBold, color = Tokens.p.text)
            Text(text = gateLine(gate), style = Type.small, color = Tokens.p.secondText)
            // Stacked: a button fills its row, so two on one row left Use the cloud with no width.
            ActionButton(text = S("gate.type_it"), onClick = onType, modifier = Modifier.fillMaxWidth().testTag("model-type"))
            if (cloud) ActionButton(text = S("gate.use_cloud"), kind = ActionKind.Second, onClick = onCloud, modifier = Modifier.fillMaxWidth().testTag("model-cloud"))
        }
    }
}

@Composable
internal fun ReadModelNotice(core: com.midknightltd.delaydue.data.Core, gate: GateState) {
    if (gate is GateState.Ready) return
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    Text(if (gate == GateState.Checking) S("gate.bar_start") else gateLine(gate), style = Type.small)
    when (gate) {
        is GateState.CanDownload -> ActionButton(S("gate.get"), onClick = { scope.launch { core.gate.download() } })
        is GateState.DownloadFailed, is GateState.CheckFailed -> ActionButton(S("gate.check"), onClick = { scope.launch { core.gate.refresh() } })
        else -> Unit
    }
}
