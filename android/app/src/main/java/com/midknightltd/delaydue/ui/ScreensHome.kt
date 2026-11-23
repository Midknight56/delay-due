package com.midknightltd.delaydue.ui

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.midknightltd.delaydue.data.Core

@Composable
fun HomeScreen(core: Core) {
    val loadProblem by core.loadProblem.collectAsState()
    ScreenFrame(title = S("home.title"), modifier = Modifier.testTag("home-screen")) {
        if (loadProblem != null) {
            ErrorLine(S("err.load"))
            ActionButton(text = S("common.retry"), primary = true, onClick = { core.reload() })
        } else {
            Text(text = S("home.empty"), style = Type.body, color = Tokens.p.text)
        }
    }
}
