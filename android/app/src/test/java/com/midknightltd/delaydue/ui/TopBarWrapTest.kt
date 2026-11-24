package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performSemanticsAction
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
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w360dp-h640dp")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TopBarWrapTest {
    @get:Rule val rule = createComposeRule()

    @Test fun statusChipsStayWholeAt360Dp() {
        TestShared.install()
        val title = "Counterrevolutionaries International"
        val sync = "Saved here"
        rule.setContent {
            Box(Modifier.width(360.dp)) {
                TopBar(title = title, syncWords = sync, onOpenLedger = {})
            }
        }

        for (chip in listOf(S("chip.online"), sync)) {
            val chipLayout = layout(chip)
            assertEquals(1, chipLayout.lineCount, chip)
            assertFalse(chipLayout.isLineEllipsized(0), chip)
            val width = chipLayout.getLineRight(0) - chipLayout.getLineLeft(0)
            assertTrue(width <= chipLayout.size.width + 1, "$chip needs $width px in a ${chipLayout.size.width} px box")
        }
        assertEquals(1, layout(title).lineCount, "The title should give space to the status chips")
    }

    // A long name (or a wide app font) ends in an ellipsis on one line; it never pushes the header to two lines.
    @Test fun aLongNameStaysOnOneLine() {
        TestShared.install()
        val title = "Counterrevolutionaries International Exhibition Relay"
        rule.setContent { Box(Modifier.width(360.dp)) { TopBar(title = title, syncWords = "Saved here", onOpenLedger = {}) } }
        assertEquals(1, layout(title).lineCount)
    }

    private fun layout(text: String): TextLayoutResult {
        val results = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText(text, useUnmergedTree = true)
            .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { assertTrue(it(results)) }
        return results.single()
    }
}
