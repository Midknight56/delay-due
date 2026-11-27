package com.midknightltd.delaydue.ui

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.text.TextLayoutResult
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

// Release walk, 25 Nov 2026, on a phone with no on device model and Cloud help off: the class picked by hand, the
// letter when the Verdict says no amount, the Case row after Write, and the arrival times at the largest font.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class WalkNotesTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private val notice = "Crew scheduling error"
    private val choice = "Your choice: outside the airline's control."

    private fun tap(text: String, scroll: Boolean = true) {
        val node = rule.onNode(hasText(text) and hasClickAction())
        val pinned = rule.onAllNodes(hasTestTag("bottom-action") and hasAnyDescendant(hasText(text))).fetchSemanticsNodes().isNotEmpty()
        if (scroll && !pinned) node.performScrollTo()
        node.performClick()
    }
    private fun waitFor(text: String) = rule.waitUntil(10_000) { rule.onAllNodesWithText(text).fetchSemanticsNodes().isNotEmpty() }
    private fun row(name: String) = rule.onAllNodesWithTag("case-block").filter(hasText(name, substring = true))

    private fun caseWith(extra: JsonObject = JsonObject(emptyMap())): DebugWorld {
        val world = DebugWorld(scope, signedIn = true, today = "2026-11-24",
            device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false))
        val core = world.core
        runBlocking { core.start() }
        Seed.workspace(core)
        rule.setContent { DelayDueApp(core) }
        rule.onNodeWithText("New delay").performClick()
        rule.onNodeWithTag("case-screen").assertExists()
        val (path, draft) = core.workspace.value.domainRecords.entries.single()
        rule.runOnIdle {
            assertTrue(core.recordDomainChange(path, JsonObject(draft + buildJsonObject {
                put("revision", 2)
                put("flight_no", "ZZ123")
                put("incident_date", "2026-11-23")
                put("sched_arrival", "2026-11-23T11:00:00-05:00")
                put("actual_arrival", "2026-11-23T17:20:00-05:00")
                put("carrier_size", "large")
                put("told_days_before", "14_or_less")
            } + extra)))
        }
        return world
    }

    private fun confirmAndPick(pick: String) {
        tap("Airline's words")
        rule.onNodeWithContentDescription("Notice text").performScrollTo().performTextReplacement(notice)
        tap("Confirm and read")
        waitFor("No model on this device. Pick the class, or turn on Cloud help.")
        tap(pick)
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun aSecondConfirmKeepsTheClassPickedByHand() {
        val world = caseWith()
        confirmAndPick("Outside the airline's control")
        waitFor(choice)
        tap("Close", scroll = false)
        tap("Airline's words")
        tap("Confirm and read")
        waitFor("Verdict")
        rule.waitForIdle()
        rule.onNodeWithText(choice).assertExists()
        assertEquals("outside", world.core.workspace.value.domainRecords.values.single().caseText("chosen_class"))
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun newWordsStillClearTheClassPickedByHand() {
        val world = caseWith()
        confirmAndPick("Outside the airline's control")
        waitFor(choice)
        tap("Close", scroll = false)
        tap("Airline's words")
        rule.onNodeWithContentDescription("Notice text").performScrollTo().performTextReplacement("Weather at the airport")
        tap("Confirm and read")
        waitFor("No model on this device. Pick the class, or turn on Cloud help.")
        rule.onAllNodesWithText(choice).assertCountEquals(0)
        assertEquals(null, world.core.workspace.value.domainRecords.values.single().caseText("chosen_class"))
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun noAmountMeansNoLetterAskingForOne() {
        caseWith(buildJsonObject { put("booking_ref", "Q4H7T2"); putJsonArray("passenger_names") { add("Sample Person") } })
        confirmAndPick("Outside the airline's control")
        waitFor("No amount under section 19")
        tap("Close", scroll = false)
        tap("Letter")
        rule.waitForIdle()
        rule.onAllNodesWithText("{{AMOUNT}}", substring = true).assertCountEquals(0)
        rule.onAllNodesWithText("Check the amount on Verdict.").assertCountEquals(0)
        rule.onAllNodesWithText("Write").filter(hasClickAction()).assertCountEquals(0)
        rule.onNodeWithText("No amount under section 19").assertExists()
        rule.onNode(hasText("Open Verdict") and hasClickAction()).assertExists()
        // No letter, so nothing to mark as sent.
        rule.onAllNodesWithText("Mark as sent").assertCountEquals(0)
        rule.onAllNodesWithText("Sent on").assertCountEquals(0)
        CaptureKit.save(rule, "walk-notes/letter-no-amount-390-light")
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun afterWriteTheCaseRowShowsTheLetter() {
        caseWith(buildJsonObject { put("booking_ref", "Q4H7T2"); putJsonArray("passenger_names") { add("Sample Person") } })
        confirmAndPick("Within the airline's control")
        waitFor("Under section 19 this pays \$700.")
        tap("Close", scroll = false)
        tap("Letter")
        tap("Write")
        waitFor("The app wrote a short letter for you.")
        tap("Close", scroll = false)
        rule.onNodeWithTag("case-screen").assertExists()
        row("Letter").assertCountEquals(1)
        row("Letter").onFirst().assert(hasText("Compensation request for booking Q4H7T2", substring = true))
        row("Letter").onFirst().assert(!hasText("Not filled yet", substring = true))
        CaptureKit.save(rule, "walk-notes/case-row-letter-written-390-light")
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun afterWriteWithAGapTheCaseRowSaysWhatToAdd() {
        caseWith()
        confirmAndPick("Within the airline's control")
        waitFor("Under section 19 this pays \$700.")
        tap("Close", scroll = false)
        tap("Letter")
        tap("Write")
        waitFor("The app wrote a short letter for you.")
        tap("Close", scroll = false)
        row("Letter").onFirst().assert(hasText("Add the booking code on Flight.", substring = true))
    }

    @Config(qualifiers = "w390dp-h844dp-notnight", fontScale = 2f) @Test fun arrivalTimesNeverWrapInsideTheTimeAtTheLargestFont() {
        caseWith()
        tap("Flight")
        for ((label, time) in listOf("Scheduled arrival" to "11:00:00-05:00", "Actual arrival" to "17:20:00-05:00")) {
            val layouts = mutableListOf<TextLayoutResult>()
            rule.onNodeWithContentDescription(label).performScrollTo()
                .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { assertTrue(it(layouts)) }
            val layout = layouts.single()
            val shown = layout.layoutInput.text.text
            val lines = (0 until layout.lineCount).map { shown.substring(layout.getLineStart(it), layout.getLineEnd(it)) }
            val plain = lines.map { it.replace("​", "") }
            assertTrue(plain.any { time in it }, "$label wraps inside the time: $lines")
        }
        CaptureKit.save(rule, "walk-notes/flight-arrival-font200-390-light")
    }
}
