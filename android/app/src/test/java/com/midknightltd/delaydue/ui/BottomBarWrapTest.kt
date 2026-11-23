package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.logic.TestShared
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w320dp-h568dp-mdpi")
class BottomBarWrapTest {
    @get:Rule val rule = createComposeRule()

    @Test fun tabsFitAndCanBePressedAtTheLargestTextSize() {
        TestShared.install()
        RuntimeEnvironment.setFontScale(2f)
        var pressed: MainTab? = null
        rule.setContent {
            Box(Modifier.width(320.dp).testTag("test-width")) {
                BottomBar(current = MainTab.Home, onSelect = { pressed = it })
            }
        }

        val bar = rule.onNodeWithTag("test-width").fetchSemanticsNode().boundsInRoot
        assertEquals(320f, bar.width)
        for (tab in MainTab.entries) {
            val button = rule.onNodeWithText(tab.title).assertIsDisplayed().assertHasClickAction()
            if (tab == MainTab.Home) button.assertIsSelected()
            val bounds = button.fetchSemanticsNode().boundsInRoot
            assertTrue(bounds.left >= bar.left && bounds.right <= bar.right, tab.title)
            assertTrue(bounds.width >= 48f && bounds.height >= 48f, tab.title)

            val results = mutableListOf<TextLayoutResult>()
            rule.onNodeWithText(tab.title, useUnmergedTree = true)
                .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { assertTrue(it(results)) }
            val layout = results.single()
            assertEquals(2f, layout.layoutInput.density.fontScale, tab.title)
            assertEquals(1, layout.lineCount, tab.title)
            assertFalse(layout.isLineEllipsized(0), tab.title)
            assertEquals(tab.title.length, layout.getLineEnd(0, visibleEnd = true), tab.title)
            // The paragraph can report the available width even when the drawn line is narrower.
            assertTrue(layout.getLineLeft(0) >= 0 && layout.getLineRight(0) <= layout.size.width + 1, tab.title)
            assertTrue(layout.getLineTop(0) >= 0 && layout.getLineBottom(0) <= layout.size.height + 1, tab.title)

            button.performTouchInput { click() }
            rule.runOnIdle { assertEquals(tab, pressed) }
        }
    }
}
