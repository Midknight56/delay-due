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
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.ledger.LedgerEntry
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertFalse
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w360dp-h640dp")
class LedgerWrapTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()

    @Test fun hidesSourceNoteWhenEveryAnswerHasASource() {
        showLedger(allSourced = true)
        rule.onNodeWithText(S("ledger.unreported")).assertDoesNotExist()
    }

    @Test fun showsSourceNoteWhenOneAnswerHasNoSource() {
        showLedger(allSourced = false)
        rule.onNodeWithText(S("ledger.unreported")).assertExists()
    }

    private fun showLedger(allSourced: Boolean) {
        TestShared.install()
        val core = DebugWorld(scope).core
        runBlocking {
            val answer = LedgerEntry("notice_reason", Side.DEVICE, true, null, null, 0, null, 0, 1)
            core.env.ledgerStore.add(answer)
            if (!allSourced) core.env.ledgerStore.add(answer.copy(side = null, at = 2))
        }
        rule.setContent { ScreensLedger(core, onBack = {}) }
        rule.onNodeWithText("1").assertExists()
    }

    @Test fun olderFeatureUsesPlainWords() {
        TestShared.install()
        assertEquals("Other request", featureWords("old_feature"))
    }

    @Test fun claimHistoryShowsTheFactsWithoutFieldNamesOrSlots() {
        TestShared.install()
        val core = DebugWorld(scope).core
        val prompt = "Write a short, polite claim letter. Use only these facts: " +
            """{"flight_no":"ZZ123","amount":700}. Keep the slots {{NAME}} and {{BOOKING}}."""
        core.whatGoesUp.recordSent(Payload("f6_letter", prompt))
        rule.setContent { ScreensWhatGoesUp(core, onBack = {}) }
        rule.onNodeWithText("Claim amount: $700", substring = true).assertExists()
        rule.onNodeWithText("flight_no", substring = true).assertDoesNotExist()
        rule.onNodeWithText("{{NAME}}", substring = true).assertDoesNotExist()
    }

    @Test fun readerHistoryShowsTheNoticeWithoutTheAnswerFields() {
        TestShared.install()
        val core = DebugWorld(scope).core
        core.whatGoesUp.recordSent(Payload("second_reader", "If no reason is given, answer not_stated.\nText:\nCrew scheduling error"))
        rule.setContent { ScreensWhatGoesUp(core, onBack = {}) }
        rule.onNodeWithText("Crew scheduling error", substring = true).assertExists()
        rule.onNodeWithText("not_stated", substring = true).assertDoesNotExist()
    }

    @Test fun ledgerTableKeepsWordsWholeAt360Dp() {
        TestShared.install()
        val feature = "CounterrevolutionariesInternational Rate schedule"
        rule.setContent {
            Box(Modifier.width(360.dp)) {
                AdaptiveTableRow(feature, "123,456,789 B", AppType.money, numeric = true, stackedValueLabel = S("up.size"))
            }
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
