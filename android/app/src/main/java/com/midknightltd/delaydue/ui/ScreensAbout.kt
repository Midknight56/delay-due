package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.logic.Shared
import kotlinx.serialization.json.jsonPrimitive

@Composable
fun ScreensAbout(
    onBack: () -> Unit,
) {
    val app = Shared.json("tables/app.json")
    ScreenFrame(
        title = S("about.title"),
        onBack = onBack,
        backLabel = S("common.back"),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            AboutNote(title = S("about.not_title"), body = S("about.not"))
            AboutNote(title = S("about.data_title"), body = S("about.evidence_data"))
            AboutNote(title = S("about.appcheck_title"), body = S("about.cloud_check"))
            AboutNote(title = S("about.licence"), body = app["maker"]?.jsonPrimitive?.content.orEmpty())
            Text(
                text = S("about.version", "v" to app["version"]?.jsonPrimitive?.content.orEmpty()),
                style = AppType.small,
                color = AppTheme.pal.secondText,
            )

            Spacer(modifier = Modifier.height(16.dp))
        }
    }
}

@Composable
private fun AboutNote(
    title: String,
    body: String,
) {
    CardBox {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = title,
                style = AppType.title,
                color = AppTheme.pal.text,
            )
            Text(
                text = body,
                style = AppType.body,
                color = AppTheme.pal.secondText,
            )
        }
    }
}
