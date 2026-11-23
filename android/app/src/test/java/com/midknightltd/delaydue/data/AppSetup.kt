package com.midknightltd.delaydue.data

import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.delaydue.ui.S

internal object AppSetup {
    val homeHeading get() = S("cases.title")

    fun completeSetup(rule: ComposeContentTestRule): String {
        rule.onNodeWithText(S("delay_setup.canada")).assertExists()
        rule.onNodeWithText(S("delay_setup.cad")).assertExists()
        rule.onNodeWithText(S("delay_setup.start")).performScrollTo().assertIsEnabled().performClick()
        rule.onNodeWithText(S("cases.empty_open")).assertExists()
        return "Delay Due"
    }
}
