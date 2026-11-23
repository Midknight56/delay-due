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
import com.midknightltd.hybridkit.preview.Attachment
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w360dp-h640dp")
class LedgerWrapTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()

    @Test fun sentLedgerKeepsWordsWholeAt360Dp() {
        TestShared.install()
        val core = DebugWorld(scope).core
        val feature = "CounterrevolutionariesInternational Rate schedule"
        core.whatGoesUp.recordSent(Payload(feature, "Example", listOf(Attachment("pdf", 123_456_789, "Example"))))
        rule.setContent {
            Box(Modifier.width(360.dp)) { ScreensWhatGoesUp(core, onBack = {}) }
        }

        val results = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText(feature, useUnmergedTree = true)
            .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { assertTrue(it(results)) }
        val layout = results.single()
        assertFalse(layout.hasVisualOverflow, "Ledger cell overflows at 360 dp: $feature")
        for (line in 0 until layout.lineCount - 1) {
            val end = layout.getLineEnd(line)
            assertTrue(end == feature.length || feature[end - 1].isWhitespace() || feature[end].isWhitespace(),
                "Ledger cell splits a word at 360 dp: ${feature.substring(0, end)} | ${feature.substring(end)}")
        }
    }
}
