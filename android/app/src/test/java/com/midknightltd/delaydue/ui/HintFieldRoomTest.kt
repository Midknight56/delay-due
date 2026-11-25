package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.logic.TestShared
import kotlin.test.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w320dp-h640dp", fontScale = 2f)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class HintFieldRoomTest {
    @get:Rule val rule = createComposeRule()

    @Test fun wrappedBookingTextHasTwelveDpAboveAndBelowInsideTheBorder() {
        TestShared.install()
        val label = S("flight.paste_label")
        val value = "Booking Q4H7T2 for flight AC123 from Toronto to Vancouver on 25 November 2026"
        rule.setContent {
            Box(Modifier.width(320.dp)) {
                HintField(label, "", value, {}, modifier = Modifier.testTag("booking-text-field"))
            }
        }

        val layouts = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText(value, useUnmergedTree = true)
            .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { assertTrue(it(layouts)) }
        val layout = layouts.single()
        assertTrue(layout.lineCount >= 3, "Booking text should wrap to at least three lines")

        // The border starts 6 dp below the label and ends at the field's bottom when there is no error.
        val labelBottom = rule.onNodeWithText(label, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.bottom
        val fieldBottom = rule.onNodeWithTag("booking-text-field", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.bottom
        val room = (fieldBottom - labelBottom - layout.size.height) / rule.density.density - 6f
        assertTrue(room >= 24f, "The box has only $room dp of room around the text (needs 12 above and 12 below)")
    }
}
