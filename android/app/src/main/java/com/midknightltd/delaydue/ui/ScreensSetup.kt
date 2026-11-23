package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.createWorkspace

@Composable
fun SetupScreen(core: Core, nav: NavState) {
    var name by rememberSaveable { mutableStateOf("") }
    var failed by rememberSaveable { mutableStateOf(false) }
    val clean = name.trim()
    ScreenFrame(title = S("setup.title")) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            HintField(label = S("setup.name"), value = name, onValueChange = { name = it; failed = false }, placeholder = S.nameHint())
            if (failed) ErrorLine(S("setup.save_failed"))
            ActionButton(
                text = S("setup.start"),
                primary = true,
                enabled = clean.codePointCount(0, clean.length) in 1..60,
                onClick = {
                    if (core.createWorkspace(clean) || core.workspace.value.record != null) {
                        nav.replace(Screen.Main(MainTab.Home))
                    } else failed = true
                },
            )
        }
    }
}
