package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.logic.TestShared
import kotlin.test.assertTrue
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h640dp", fontScale = 2f)
class FrameLinearFitTest {
    @get:Rule val rule = createComposeRule()

    @Before fun setUp() {
        TestShared.install()
        LinearFont.on(2f)
    }

    @After fun tearDown() { LinearFont.off() }

    @Test fun appNameAndListRowFitInNarrowSpaceAtDoubleTextSize() {
        val title = S("app.name")
        val rowName = S("verdict.compensation")
        rule.setContent {
            Column(Modifier.width(320.dp)) {
                // Delay Due is short. Leave 148 dp for it and 212 dp for the row name to exercise both fits.
                TopBar(modifier = Modifier.width(216.dp), onOpenLedger = {})
                ListCard(modifier = Modifier.width(244.dp)) { ListRow(name = rowName) }
            }
        }

        val titleLayout = layout(title)
        val rowLayout = layout(rowName)
        val text = rowLayout.layoutInput.text.text
        val splitWord = (0 until rowLayout.lineCount - 1).any { line ->
            val end = rowLayout.getLineEnd(line, visibleEnd = false)
            end in 1 until text.length && !text[end - 1].isWhitespace() && !text[end].isWhitespace()
        }
        val errors = buildList {
            if (titleLayout.isLineEllipsized(0)) add("TopBar title ends in an ellipsis")
            if (splitWord) add("ListRow name splits a word across lines")
        }
        assertTrue(errors.isEmpty(), errors.joinToString())
    }

    private fun layout(text: String): TextLayoutResult {
        val results = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText(text, useUnmergedTree = true)
            .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { assertTrue(it(results)) }
        return results.single()
    }
}
