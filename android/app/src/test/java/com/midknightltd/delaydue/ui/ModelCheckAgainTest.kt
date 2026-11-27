package com.midknightltd.delaydue.ui

import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

// With no model, "Check again" checks again and then says so by the button, and TalkBack reads it out (a polite live
// region); before, the press showed nothing.
@RunWith(RobolectricTestRunner::class)
class ModelCheckAgainTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun checkAgainWithNoModelSaysItIsStillMissingReadOutToScreenReaders() {
        val world = DebugWorld(scope)
        rule.setContent { ScreensModel(world.core, onBack = {}) }
        rule.waitUntil(5_000) { rule.onAllNodesWithText("Check again").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("gate-still-none").assertDoesNotExist()
        rule.onNodeWithText("Check again").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("gate-still-none").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("gate-still-none")
            .assertTextEquals(LINE)
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, LiveRegionMode.Polite))
    }

    @Test fun checkAgainShowsProgressAndDisablesTheButtonUntilTheCheckEnds() {
        val device = FakeDeviceControl()
        val world = DebugWorld(scope, device)
        rule.setContent { ScreensModel(world.core, onBack = {}) }
        val retry = rule.onNodeWithText("Check again")
        rule.waitUntil(5_000) { rule.onAllNodesWithText("Check again").fetchSemanticsNodes().isNotEmpty() }
        val finish = CompletableDeferred<Unit>()
        rule.runOnIdle { device.beforeStatusCheck = { finish.await() } }
        try {
            retry.performScrollTo().performClick()
            rule.onNodeWithText("Checking this device.")
                .assert(SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, LiveRegionMode.Polite))
            retry.assertIsNotEnabled()
        } finally {
            finish.complete(Unit)
        }
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("gate-still-none").fetchSemanticsNodes().isNotEmpty() }
        retry.assertIsEnabled()
    }
}

private const val LINE = "Checked just now: still no on device model."
