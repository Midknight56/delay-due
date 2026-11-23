package com.midknightltd.delaydue.data

import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import com.midknightltd.delaydue.ui.S

internal object AppSetup {
    val homeHeading get() = S("home.title")

    fun completeSetup(rule: ComposeContentTestRule): String {
        val name = "New workspace"
        rule.onNode(hasSetTextAction()).performTextInput(name)
        rule.onNodeWithText(S("setup.start")).assertIsEnabled().performClick()
        rule.onNodeWithText(S("home.empty")).assertExists()
        return name
    }
}
