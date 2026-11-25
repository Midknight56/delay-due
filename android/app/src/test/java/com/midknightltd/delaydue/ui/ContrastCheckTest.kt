package com.midknightltd.delaydue.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.data.createCase
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Drawn text stands out from what is behind it, measured on the pixels (CaptureKit.contrastProblems). A palette test
 * checks only the pairs it lists: an app drew "Ready to send." in a chip's fill colour on a white card (1.05 to 1) and
 * every palette pair still passed.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ContrastCheckTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    /** The check catches what it is for: pale words on white are named, dark words on white are not. */
    @Test fun aPlantedPaleTextIsNamed() {
        rule.setContent {
            Column(Modifier.background(Color.White)) {
                Text("Pale words", color = Color(0xFFCDEFE6))
                Text("Dark words", color = Color(0xFF0B2233))
                Text("Gone words", color = Color.White)
                Text("!", color = Color(0xFF0B2233))
            }
        }
        val named = CaptureKit.contrastProblems(rule)
        assertTrue(named.size == 2 && "Pale words" in named[0] && "Gone words" in named[1],
            "the pale and the white on white words are named, the dark words and the dark \"!\" are not: $named")
    }

    /** A chip's fill used as words on the screen's ground is named (the trap Palette.success set when it was a fill). */
    @Test fun aChipFillUsedAsWordsIsNamed() {
        rule.setContent {
            ProvideAppPalette {
                Column(Modifier.background(Tokens.p.surface).padding(16.dp)) { Text("Ready to send.", color = Tokens.p.deviceChip) }
            }
        }
        val p = Palette.default
        val ratio = com.midknightltd.hybridkit.a11y.Contrast.ratio(p.deviceChip.toArgb(), p.surface.toArgb())
        // Only a pale fill is a trap; a palette whose chip fill reads as words passes either way.
        if (ratio < 4.5) assertTrue(CaptureKit.contrastProblems(rule).any { "Ready to send." in it }, "fill at $ratio to 1 was not named")
    }

    /** Words in a dialog are measured in the dialog's own picture, not the screen behind it. */
    @Test fun aPaleTextInADialogIsNamed() {
        rule.setContent {
            ProvideAppPalette {
                Column(Modifier.background(Tokens.p.background).padding(16.dp)) { Text("Behind words", color = Tokens.p.text) }
                ThemedDialog(
                    onDismissRequest = {},
                    title = { Text("Dialog title", color = Tokens.p.text) },
                    text = { Text("Pale in the dialog", color = Tokens.p.surface) },
                    confirmButton = { Text("Dialog button", color = Tokens.p.text) },
                )
            }
        }
        rule.waitForIdle()
        val dialog = rule.onNode(isDialog(), useUnmergedTree = true)
        // Measured in the dialog node's picture and in the picture its own view draws: an app's test phone pictured the
        // dialog node as the screen behind it, and only its own view showed the dialog.
        val named = CaptureKit.contrastProblems(rule, dialog)
        assertEquals(named, CaptureKit.contrastProblems(rule, dialog, ownView = true), "both pictures name the same words")
        CaptureKit.dir.resolve("contrast").apply { mkdirs() }.resolve("dialog.png").outputStream().use {
            CaptureKit.drawn(rule, dialog.fetchSemanticsNode()).compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
        }
        assertTrue(named.size == 1 && "Pale in the dialog" in named[0], "only the pale words are named: $named")
    }

    private fun parts() {
        rule.setContent {
            ProvideAppPalette {
                Column(Modifier.background(Tokens.p.background).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    for (kind in ChipKind.entries) ChipView("Chip ${kind.name}", kind)
                    for (kind in ActionKind.entries) ActionButton("Button ${kind.name}", onClick = {}, kind = kind)
                    QuietButton("Quiet button", onClick = {})
                    WaitCard("Reading", "One moment")
                    ErrorLine("Could not save.")
                    SectionTitle("Section")
                    CardBox { Text("Card words", color = Tokens.p.text) }
                    CardBox(raised = true) { Text("Raised words", color = Tokens.p.secondOnRaised) }
                    Text("Good words", color = Tokens.p.success)
                    Text("Note words", color = Tokens.p.warning)
                }
            }
        }
        rule.waitForIdle()
    }

    @Config(qualifiers = "w390dp-h1400dp-notnight") @Test fun kitPartsReadInLight() {
        parts()
        assertEquals(emptyList(), CaptureKit.contrastProblems(rule))
    }

    @Config(qualifiers = "w390dp-h1400dp-night") @Test fun kitPartsReadInDark() {
        parts()
        assertEquals(emptyList(), CaptureKit.contrastProblems(rule))
    }

    private fun screens(case: String) = listOf(Screen.Tour, Screen.Setup, Screen.Main(MainTab.Home), Screen.Main(MainTab.More),
        Screen.Case(case)) + CaseSection.entries.map { Screen.Case(case, it) } + listOf(Screen.RulePack,
        Screen.GateScreen, Screen.WhatGoesUpScreen(), Screen.LedgerScreen, Screen.AboutScreen)

    private fun everyScreen(): List<String> {
        val out = mutableListOf<String>()
        val screen = androidx.compose.runtime.mutableStateOf<Screen?>(null)
        val w = DebugWorld(scope)
        runBlocking { w.core.start() }
        Seed.workspace(w.core)
        val case = checkNotNull(w.core.createCase(checkNotNull(w.core.workspace.value.record).id))
        rule.setContent { screen.value?.let { s -> androidx.compose.runtime.key(s) { DelayDueApp(w.core, s) } } }
        for (s in screens(case)) {
            rule.runOnIdle { screen.value = s }
            rule.waitForIdle()
            out += CaptureKit.contrastProblems(rule).map { "$s: $it" }
        }
        return out
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun everyScreenReadsInLight() = assertEquals(emptyList(), everyScreen())
    @Config(qualifiers = "w390dp-h844dp-night") @Test fun everyScreenReadsInDark() = assertEquals(emptyList(), everyScreen())
}
