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
import com.midknightltd.delaydue.logic.bytesText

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
                            Text(text = e.text, style = AppType.small, color = AppTheme.pal.text, maxLines = 6)
                        }
                    }
                }
            } else {
                CardBox {
                    Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                        Text(text = S("up.sync_line"), style = AppType.body, color = AppTheme.pal.text)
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
