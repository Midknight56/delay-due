package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.unit.sp
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasClickAction
import androidx.compose.foundation.layout.Box
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import com.midknightltd.delaydue.logic.TestShared
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

// The frame of the 24 Nov 2026 redesign: header row 1 is Back (or the app icon and name) with the two status chips,
// each an icon and a word; the screen's large title is first in the screen; tabs are an icon over a label, the active
// one with the filled icon; an off button is dashed, not faded; list rows.
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w393dp-h851dp")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FrameTest {
    @get:Rule val rule = createComposeRule()

    @Test fun homeHeaderHasTheNameAndTwoChipsWithIcons() {
        TestShared.install()
        rule.setContent { TopBar(title = "Delay Due", syncWords = "Saved here", syncIcon = "check_circle", onOpenLedger = {}) }
        rule.onNodeWithText("Delay Due").assertIsDisplayed()
        rule.onNodeWithTag("icon:wifi", useUnmergedTree = true).assertIsDisplayed()
        rule.onNodeWithTag("icon:check_circle", useUnmergedTree = true).assertIsDisplayed()
    }

    @Test fun aScreenWithBackPutsItInRowOneInPlaceOfTheName() {
        TestShared.install()
        var backs = 0
        rule.setContent {
            ProvideHead {
                Column {
                    TopBar(title = "Delay Due", onOpenLedger = {})
                    ScreenFrame(title = "Ledger", onBack = { backs++ }) { Text("body") }
                }
            }
        }
        rule.onNodeWithText("Delay Due").assertDoesNotExist()
        rule.onNodeWithTag("icon:arrow_back", useUnmergedTree = true).assertIsDisplayed()
        rule.onNodeWithText(S("common.back")).performClick()
        assertEquals(1, backs)
        rule.onNodeWithText("Ledger").assertIsDisplayed()
    }

    @Test fun closeUsesTheCloseIcon() {
        TestShared.install()
        rule.setContent {
            ProvideHead { Column { TopBar(title = "Delay Due"); ScreenFrame(title = "Model", onClose = {}) { Text("body") } } }
        }
        rule.onNodeWithTag("icon:close", useUnmergedTree = true).assertIsDisplayed()
        rule.onNodeWithText(S("common.close")).assertIsDisplayed()
    }

    @Test fun tabsHaveAnIconOverTheLabelTheActiveOneFilled() {
        TestShared.install()
        rule.setContent { BottomBar(current = MainTab.Home, onSelect = {}) }
        val icon = rule.onNodeWithTag("icon:${MainTab.Home.icon}-fill", useUnmergedTree = true).assertIsDisplayed().fetchSemanticsNode().boundsInRoot
        val label = rule.onNodeWithText(MainTab.Home.title, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue(icon.bottom <= label.top + 1, "icon $icon should sit over label $label")
        rule.onNodeWithTag("icon:more_horiz", useUnmergedTree = true).assertIsDisplayed()
    }

    @Config(qualifiers = "w320dp-h640dp", fontScale = 2f)
    @Test fun wrappedChipsStartAtTheContentEdge() {
        TestShared.install()
        rule.setContent { TopBar(title = "Delay Due", syncWords = "Saved here", onOpenLedger = {}, onBack = {}) }
        val density = rule.density.density
        for (tag in listOf("chip:signal", "chip:sync")) {
            val left = rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.left / density
            assertTrue(kotlin.math.abs(left - 16f) <= 1f, "$tag starts at $left dp, not at the 16 dp content edge")
        }
    }

    @Test fun anIconDrawsInk() {
        TestShared.install()
        rule.setContent { AppIcon("wifi", tint = Palette.default.text, size = 48.sp) }
        val img = rule.onNodeWithTag("icon:wifi").captureToImage().asAndroidBitmap()
        // Ink is a pixel in the icon's own colour; the capture has the window's background behind the icon.
        val ink = Palette.default.text.toArgb()
        fun near(c: Int) = listOf(android.graphics.Color::red, android.graphics.Color::green, android.graphics.Color::blue)
            .all { kotlin.math.abs(it(c) - it(ink)) < 40 }
        val inked = (0 until img.width).sumOf { x -> (0 until img.height).count { y -> near(img.getPixel(x, y)) } }
        assertTrue(inked > img.width * img.height / 20, "only $inked of ${img.width * img.height} pixels have ink")
    }

    @Test fun anOffButtonIsDashedOnTheRaisedFill() {
        val p = Palette.default
        val off = buttonLook(ActionKind.Main, enabled = false, p)
        assertTrue(off.dashed)
        assertEquals(p.raised, off.fill)
        assertEquals(p.secondOnRaised, off.ink)
        val on = buttonLook(ActionKind.Main, enabled = true, p)
        assertEquals(false, on.dashed)
        assertEquals(p.main, on.fill)
    }

    @Test fun aListRowShowsNameValueAndChevronAndTakesTheTap() {
        TestShared.install()
        var taps = 0
        rule.setContent { ListCard { ListRow(name = "Model", value = "Ready", lead = "check_circle", onClick = { taps++ }) } }
        rule.onNodeWithText("Ready").assertIsDisplayed()
        rule.onNodeWithTag("icon:chevron_right", useUnmergedTree = true).assertIsDisplayed()
        rule.onNodeWithText("Model").performClick()
        assertEquals(1, taps)
    }

    @Test fun aTaskScreenPinsItsActionAndTheTabBarHides() {
        TestShared.install()
        lateinit var head: HeadState
        rule.setContent {
            ProvideHead {
                head = LocalHead.current
                ScreenFrame(title = "Send", onBack = {}, bottom = { ActionButton(text = "Send now", onClick = {}) }) { Text("body") }
            }
        }
        rule.onNodeWithText("Send now").assertIsDisplayed()
        rule.runOnIdle { assertTrue(head.hasBottom) }
    }

    // A task screen with no single next step (the board's Verdict) still drops the tab bar, and pins nothing.
    @Test fun aTaskScreenWithNothingPinnedHidesTheTabBar() {
        TestShared.install()
        lateinit var head: HeadState
        rule.setContent {
            ProvideHead {
                head = LocalHead.current
                ScreenFrame(title = "Verdict", onClose = {}, task = true) { Text("body") }
            }
        }
        rule.onNodeWithTag("bottom-action").assertDoesNotExist()
        rule.runOnIdle { assertTrue(head.hasBottom) }
    }

    @Test fun aButtonDrawsItsIconBeforeItsWords() {
        TestShared.install()
        rule.setContent { ActionButton(text = "New", onClick = {}, icon = "check") }
        val icon = rule.onNodeWithTag("icon:check", useUnmergedTree = true).assertIsDisplayed().fetchSemanticsNode().boundsInRoot
        val words = rule.onNodeWithText("New", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue(icon.right <= words.left, "icon $icon should sit before words $words")
        rule.onNode(hasText("New") and hasClickAction()).assertIsDisplayed()
    }

    // Spacing the app gates measure: 12 dp between tabs, 12 dp under the header's chips.
    @Test fun tabsAre12DpApartAndTheHeaderLeaves12DpUnderItsChips() {
        TestShared.install()
        rule.setContent {
            Column {
                Box(Modifier.testTag("bar")) { TopBar(title = "Delay Due", syncWords = "Saved here", onOpenLedger = {}) }
                BottomBar(current = MainTab.Home, onSelect = {})
            }
        }
        val d = rule.density.density
        val tabs = MainTab.entries.map { rule.onNode(hasText(it.title) and hasClickAction()).fetchSemanticsNode().boundsInRoot }
        for (i in 1 until tabs.size) assertTrue((tabs[i].left - tabs[i - 1].right) / d >= 11.5f, "tabs ${(tabs[i].left - tabs[i - 1].right) / d} dp apart")
        val bar = rule.onNodeWithTag("bar").fetchSemanticsNode().boundsInRoot
        val chip = rule.onNode(hasText("Saved here") and hasClickAction()).fetchSemanticsNode().boundsInRoot
        assertTrue((bar.bottom - chip.bottom) / d >= 11.5f, "${(bar.bottom - chip.bottom) / d} dp under the sync chip")
    }

    // At the largest font size a tab label grows to 1.1 times (1.2 left a bold "Policy" 6 dp inside its tab), no more, so a long label still fits a 320 dp phone.
    @Config(qualifiers = "w320dp-h640dp", fontScale = 2f)
    @Test fun aTabLabelGrowsNoMoreThan1Point1Times() {
        TestShared.install()
        rule.setContent { BottomBar(current = MainTab.Home, onSelect = {}) }
        val results = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
        rule.onNodeWithText(MainTab.Home.title, useUnmergedTree = true)
            .performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.GetTextLayoutResult) { assertTrue(it(results)) }
        val style = results.single().layoutInput.style
        val scale = results.single().layoutInput.density.fontScale
        assertTrue(style.fontSize.value * scale <= 14f * 1.1f + 0.01f, "label at ${style.fontSize.value * scale} sp")
    }

    // Two rows in one card: their tap areas 12 dp apart (the hairline in the gap); an off row cannot be pressed.
    @Test fun rowsInACardAre12DpApartAndAnOffRowIsOff() {
        TestShared.install()
        rule.setContent {
            ListCard {
                ListRow(name = "Export", onClick = {})
                ListRow(name = "Import", onClick = {}, divider = true, enabled = false)
            }
        }
        val d = rule.density.density
        val a = rule.onNode(hasText("Export") and hasClickAction()).fetchSemanticsNode().boundsInRoot
        val b = rule.onNode(hasText("Import") and hasClickAction()).assertIsNotEnabled().fetchSemanticsNode().boundsInRoot
        assertTrue((b.top - a.bottom) / d >= 11.5f, "rows ${(b.top - a.bottom) / d} dp apart")
    }

    // Back and the sync chip share header row 1: at least 12 dp between them, at 320 dp with a true 200% text size
    // (every size doubled, as on the board and Android 13; the system curve of Android 14 grows text less and hid this).
    @Config(qualifiers = "w320dp-h640dp", fontScale = 2f)
    @Test fun backAndTheChipsKeep12DpBetween() {
        TestShared.install()
        LinearFont.on(2f)
        try { backAndChips() } finally { LinearFont.off() }
    }

    // Every length of sync words: the gap is smallest when Back and the chips only just fit on one row.
    private fun backAndChips() {
        val full = "Saved on this phone a moment ago"
        var words by androidx.compose.runtime.mutableStateOf(full.take(1))
        rule.setContent { TopBar(title = "Delay Due", syncWords = words, onOpenLedger = {}, onBack = {}) }
        val d = rule.density.density
        for (n in 1..full.length) {
            rule.runOnIdle { words = full.take(n) }
            val back = rule.onNode(hasText(S("common.back")) and hasClickAction()).fetchSemanticsNode().boundsInRoot
            for (tag in listOf("chip:signal", "chip:sync")) {
                val chip = rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
                val sameRow = chip.top < back.bottom && chip.bottom > back.top
                if (sameRow) assertTrue((chip.left - back.right) / d >= 11.5f, "\"${full.take(n)}\": $tag ${(chip.left - back.right) / d} dp from Back")
            }
        }
    }

    @Test fun aClosedScreenTakesItsBackAway() {
        TestShared.install()
        lateinit var head: HeadState
        var shown by androidx.compose.runtime.mutableStateOf(true)
        rule.setContent {
            ProvideHead {
                head = LocalHead.current
                if (shown) ScreenFrame(title = "Ledger", onBack = {}) { Text("body") }
            }
        }
        rule.runOnIdle { shown = false }
        rule.runOnIdle { assertNull(head.back) }
    }
}
