package com.midknightltd.delaydue.ui

import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.data.createCase
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * A 320 x 568 dp phone at a true 200% text size WITH its own bars (24 dp status bar above, 48 dp navigation bar below):
 * every area that scrolls up and down keeps a quarter of the screen, on each screen, with the plain header and with the
 * model download bar under it (the tallest top there is). Each case section is also opened as its sheet.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class ScrollRoomBarsTest(private val screen: String, private val state: String) {
    companion object {
        private val screens = listOf("cases", "more", "case", "flight", "words", "verdict", "evidence", "letter", "reminders",
            "rule-pack", "model", "ledger", "about", "what-goes-up")

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0} {1}")
        fun cases(): List<Array<Any>> = screens.flatMap { s -> listOf("plain", "downloading").map { arrayOf<Any>(s, it) } }
    }

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); RuntimeEnvironment.setFontScale(2f); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun phoneBars() {
        val d = rule.density.density
        rule.runOnUiThread {
            val insets = WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, (24 * d).toInt(), 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, (48 * d).toInt()))
                .build()
            ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById<ViewGroup>(android.R.id.content), insets)
        }
        rule.waitForIdle()
    }

    @Test fun everyScrollingAreaKeepsAQuarterOfTheScreen() {
        val downloading = state == "downloading"
        val w = DebugWorld(scope, device = FakeDeviceControl(if (downloading) DeviceStatus.DOWNLOADING else DeviceStatus.UNAVAILABLE), signedIn = true)
        runBlocking { w.core.start(); if (downloading) w.core.gate.refresh() }
        Seed.workspace(w.core)
        val id = checkNotNull(w.core.createCase(checkNotNull(w.core.workspace.value.record).id))
        val start = when (screen) {
            "cases" -> Screen.Main(MainTab.Home)
            "more" -> Screen.Main(MainTab.More)
            "case" -> Screen.Case(id)
            "flight" -> Screen.Case(id, CaseSection.Flight)
            "words" -> Screen.Case(id, CaseSection.Words)
            "verdict" -> Screen.Case(id, CaseSection.Verdict)
            "evidence" -> Screen.Case(id, CaseSection.Evidence)
            "letter" -> Screen.Case(id, CaseSection.Letter)
            "reminders" -> Screen.Case(id, CaseSection.Reminders)
            "rule-pack" -> Screen.RulePack
            "model" -> Screen.GateScreen
            "ledger" -> Screen.LedgerScreen
            "about" -> Screen.AboutScreen
            else -> Screen.WhatGoesUpScreen(false)
        }
        rule.setContent { DelayDueApp(w.core, start) }
        rule.waitForIdle()
        phoneBars()
        if (downloading) rule.onNodeWithTagExists("model-bar")
        // The header is still there (pinned at normal text, at the top of the page at large text).
        assertEquals("$screen $state: header", true,
            rule.onAllNodes(androidx.compose.ui.test.hasText(S("chip.online")), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty())
        CaptureKit.save(rule, "scroll-room/$screen-$state")
        val problems = CaptureKit.scrollRoomProblems(rule, rule.density.density)
        // For the record: the same screen after one swipe up of its page.
        rule.onAllNodes(androidx.compose.ui.test.SemanticsMatcher.keyIsDefined(androidx.compose.ui.semantics.SemanticsProperties.VerticalScrollAxisRange), useUnmergedTree = true)
            .fetchSemanticsNodes().maxByOrNull { it.boundsInRoot.height }?.let { node ->
                rule.onAllNodes(androidx.compose.ui.test.SemanticsMatcher("page") { it.id == node.id }, useUnmergedTree = true)[0]
                    .performTouchInput { swipeUp(startY = bottom * 0.95f, endY = top + 1f, durationMillis = 800) }
                rule.waitForIdle()
                CaptureKit.save(rule, "scroll-room/$screen-$state-scrolled")
            }
        assertEquals("$screen $state", emptyList<String>(), problems)
    }

    private fun androidx.compose.ui.test.junit4.ComposeContentTestRule.onNodeWithTagExists(tag: String) {
        val n = onAllNodes(androidx.compose.ui.test.hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNodes().size
        assertEquals("$tag shown", 1, n)
    }
}
