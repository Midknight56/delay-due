package com.midknightltd.delaydue.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import kotlinx.serialization.json.JsonObject

enum class CaseSection(val word: String) {
    Flight("case.flight"),
    Words("case.words"),
    Verdict("case.verdict"),
    Evidence("case.evidence"),
    Letter("case.letter"),
    Reminders("case.reminders"),
}

@Composable
fun CaseScreen(record: JsonObject?, screen: Screen.Case, nav: NavState) {
    val sheet = screen.sheet
    val tag = Modifier.testTag("case-screen")
    ScreenFrame(title = S("case.title"), onBack = { nav.back() },
        modifier = if (sheet == null) tag else tag.clearAndSetSemantics {}) {
        if (record == null) {
            Text(S("case.missing"), style = Type.body)
        } else {
            for (section in CaseSection.entries) {
                CaseCard(modifier = Modifier.testTag("case-block"), onClick = { nav.to(screen.copy(sheet = section)) }) {
                    Text(S(section.word), style = Type.heading, modifier = Modifier.semantics { heading() })
                    Text(S("case.empty"), style = Type.small)
                }
            }
        }
    }
    if (record != null && sheet != null) {
        ThemedDialog(
            onDismissRequest = { nav.back() },
            modifier = Modifier.testTag("case-sheet"),
            title = { Text(S(sheet.word), style = Type.title) },
            confirmButton = { QuietButton(S("common.close"), onClick = { nav.back() }) },
        )
    }
}

@Composable
internal fun CaseCard(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val shape = RoundedCornerShape(Tokens.corner)
    Column(
        modifier.fillMaxWidth().heightIn(min = Tokens.buttonHeight).clip(shape)
            .background(Tokens.p.surface).border(Tokens.hairline, Tokens.p.line, shape)
            .clickable(role = Role.Button, onClick = onClick).padding(Tokens.gap),
        verticalArrangement = Arrangement.spacedBy(Tokens.inner),
    ) { content() }
}
