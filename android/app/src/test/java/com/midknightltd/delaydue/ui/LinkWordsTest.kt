package com.midknightltd.delaydue.ui

import androidx.compose.runtime.CompositionLocalProvider
import com.midknightltd.hybridkit.base.GoogleToken

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class LinkWordsTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun aClosedPickerUsesTheExactSharedLine() {
        check(GoogleToken.Cancelled("TYPE_USER_CANCELED:16"), "more-link-cancelled", "Google sign in did not finish. Try again.")
    }

    @Test fun aBlockedWindowUsesTheExactSharedLine() {
        check(GoogleToken.Failed("auth/popup-blocked"), "more-link-blocked",
            "Your browser closed the Google window. Allow popups for this site, then try again.")
    }

    private fun check(answer: GoogleToken, tag: String, expected: String) {
        val w = DebugWorld(scope)
        Seed.workspace(w.core)
        rule.setContent {
            CompositionLocalProvider(LocalGoogleToken provides { answer }) {
                DelayDueApp(w.core, Screen.Main(MainTab.More))
            }
        }
        for (control in listOf("more-account", "more-link-google")) {
            rule.onNodeWithTag(control, useUnmergedTree = true).performScrollTo().performClick()
        }
        rule.onNodeWithTag(tag, useUnmergedTree = true).performScrollTo().assertTextEquals(expected)
    }

}
