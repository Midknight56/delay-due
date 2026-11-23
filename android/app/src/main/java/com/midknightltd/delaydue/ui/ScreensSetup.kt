package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.caseDefaults
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.createWorkspace
import com.midknightltd.delaydue.logic.Shared

@Composable
fun SetupScreen(core: Core, nav: NavState) {
    var failed by rememberSaveable { mutableStateOf(false) }
    ScreenFrame(title = S("delay_setup.title")) {
        Text(S("delay_setup.pack"), style = Type.smallBold)
        SetupOption(S("delay_setup.canada"))
        Text(S("delay_setup.pack_name"), style = Type.small)
        Text(S("delay_setup.currency"), style = Type.smallBold)
        SetupOption(caseDefaults.caseField("currency"), mono = true)
        if (failed) ErrorLine(S("setup.save_failed"))
        ActionButton(text = S("delay_setup.start"), primary = true, onClick = {
            val name = Shared.json("tables/app.json").caseField("app_name")
            if (core.createWorkspace(name) || core.workspace.value.record != null) {
                nav.replace(Screen.Main(MainTab.Home))
            } else failed = true
        })
    }
}

@Composable
private fun SetupOption(text: String, mono: Boolean = false) {
    CardBox(modifier = Modifier.selectableGroup()) {
        Row(
            modifier = Modifier.fillMaxWidth().selectable(selected = true, role = Role.RadioButton, onClick = {}),
            horizontalArrangement = Arrangement.spacedBy(Tokens.inner),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            RadioButton(
                selected = true,
                onClick = null,
                colors = RadioButtonDefaults.colors(selectedColor = Tokens.p.text),
            )
            Text(text, style = if (mono) Type.money else Type.bodyBold)
        }
    }
}
