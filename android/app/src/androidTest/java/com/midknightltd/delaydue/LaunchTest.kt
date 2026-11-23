package com.midknightltd.delaydue

import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.midknightltd.delaydue.ui.S
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LaunchTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test fun newInstallShowsTheTour() {
        rule.onNodeWithText(S.tourCopy(1, title = true)).assertExists()
    }
}
