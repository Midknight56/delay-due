package com.midknightltd.delaydue.ui

import androidx.compose.runtime.CompositionLocalProvider
import com.midknightltd.delaydue.logic.TestShared
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals
import kotlin.test.assertTrue

// The app's look (Tokens.capitals, Tokens.raisedButtons, through LocalLook): some boards set titles, buttons and Back in
// capitals, and some draw buttons flat. Only the drawn letters change: tests and screen readers read the words as written.
// Every test sets the look it checks, so the file passes in an app whose own look is capitals or flat.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class LookTest {
    @get:Rule val rule = createComposeRule()

    private fun drawn(node: SemanticsNode): String {
        val out = mutableListOf<TextLayoutResult>()
        node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(out)
        return out.single().layoutInput.text.text
    }

    @Test fun capitalsDrawTheButtonBackAndTitleInCapitalsAndKeepTheWordsAsWritten() {
        TestShared.install()
        rule.setContent {
            CompositionLocalProvider(LocalLook provides Look(capitals = true)) {
                ProvideHead {
                    androidx.compose.foundation.layout.Column {
                        TopBar(title = "Delay Due")
                        ScreenFrame(title = "Kit editor", onBack = {}) {
                            ActionButton("Save kit", onClick = {})
                        }
                    }
                }
            }
        }
        assertEquals("SAVE KIT", drawn(rule.onNodeWithText("Save kit", useUnmergedTree = true).fetchSemanticsNode()))
        assertEquals("KIT EDITOR", drawn(rule.onNodeWithText("Kit editor", useUnmergedTree = true).fetchSemanticsNode()))
        assertEquals(S("common.back").uppercase(), drawn(rule.onNodeWithText(S("common.back"), useUnmergedTree = true).fetchSemanticsNode()))
    }

    @Test fun withoutCapitalsTheWordsAreDrawnAsWritten() {
        TestShared.install()
        rule.setContent { CompositionLocalProvider(LocalLook provides Look(capitals = false)) { ActionButton("Save kit", onClick = {}) } }
        assertEquals("Save kit", drawn(rule.onNodeWithText("Save kit", useUnmergedTree = true).fetchSemanticsNode()))
    }

    // A capitals title is wider than its written letters: the fit measures the capitals, so the word stays whole.
    @Config(qualifiers = "w320dp-h640dp", fontScale = 2f)
    @Test fun aCapitalsTitleStaysWhole() {
        TestShared.install()
        rule.setContent {
            CompositionLocalProvider(LocalLook provides Look(capitals = true)) {
                ProvideHead { ScreenFrame(title = "Reimbursements", onBack = {}) {} }
            }
        }
        val out = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText("Reimbursements", useUnmergedTree = true).fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action?.invoke(out)
        assertEquals("REIMBURSEMENTS", out.single().layoutInput.text.text)
        assertEquals(1, out.single().lineCount, "the capitals title broke over ${out.single().lineCount} lines")
    }

    // A raised button draws a shade band under its fill; a flat one has none: the band 3 dp above its bottom (the box
    // around the whole button) is the button's own fill, not the shade. The tag sits on a box around the button, because
    // the button's own tap area covers only its fill.
    @Test fun aFlatButtonHasNoRaisedEdge() {
        TestShared.install()
        rule.setContent {
            androidx.compose.foundation.layout.Column {
                CompositionLocalProvider(LocalLook provides Look(raisedButtons = true)) {
                    androidx.compose.foundation.layout.Box(Modifier.testTag("raised")) { ActionButton("Save kit", onClick = {}) }
                }
                CompositionLocalProvider(LocalLook provides Look(raisedButtons = false)) {
                    androidx.compose.foundation.layout.Box(Modifier.testTag("flat")) { ActionButton("Save kit", onClick = {}) }
                }
            }
        }
        fun bandIsFill(tag: String): Boolean {
            val b = rule.onNodeWithTag(tag).captureToImage().asAndroidBitmap()
            val band = b.getPixel(b.width / 4, b.height - 1 - Math.round(3 * rule.density.density))
            return band == b.getPixel(b.width / 4, b.height / 2)
        }
        assertTrue(!bandIsFill("raised"), "the control: a raised button shows its shade band under the fill")
        assertTrue(bandIsFill("flat"), "the flat button still draws the raised shade band")
    }

}
