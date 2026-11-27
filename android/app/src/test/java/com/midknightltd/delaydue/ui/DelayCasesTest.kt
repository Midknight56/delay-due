package com.midknightltd.delaydue.ui

import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import com.midknightltd.delaydue.data.BOOKING_PASTE
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class DelayCasesTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val blocks = listOf("Flight", "Airline's words", "Verdict", "Evidence", "Letter", "Reminders")

    @Before fun resources() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test fun setupSavesOnceAndShowsTheCasesEmptyState() {
        val world = DebugWorld(scope, online = false)
        var workspaceWrites = 0
        world.store.onSave = { next -> if (next.record != world.store.workspace.record) workspaceWrites++ }
        rule.setContent { DelayDueApp(world.core) }
        rule.onNodeWithText("Skip").performClick()
        rule.onNodeWithText("Canada").assertIsSelected()
        rule.onNodeWithText("Air Passenger Protection Regulations", substring = true).assertExists()
        rule.onNodeWithText("CAD").assertIsSelected()
        rule.onNodeWithText("Start").performScrollTo().performClick()
        rule.onNode(hasText("Cases") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Heading)).assertExists()
        rule.onNodeWithText("No open cases yet.").assertExists()
        rule.onNodeWithTag("cases-empty-art").assertExists()
        assertEquals(1, workspaceWrites)
        assertTrue(world.core.workspace.value.domainRecords.isEmpty())
    }

    // Each case part is a task screen, as on the board: no tab bar, and its one next step pinned at the bottom.
    @Test fun aCasePartIsATaskScreenWithItsStepPinned() {
        openCase()
        val tab = hasText("More") and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)
        rule.onNode(tab).assertExists()
        val pinned = mapOf("Flight" to "Save flight", "Airline's words" to "Confirm and read")
        for (title in blocks) {
            rule.onNode(hasText(title) and hasClickAction()).performScrollTo().performClick()
            rule.onNodeWithTag("case-sheet").assertExists()
            rule.onNode(tab).assertDoesNotExist()
            val step = pinned[title]
            if (step != null) rule.onNode(hasTestTag("bottom-action") and hasAnyDescendant(hasText(step))).assertExists()
            else rule.onNodeWithTag("bottom-action").assertDoesNotExist()
            rule.onNodeWithText("Close").performClick()
        }
        rule.onNode(tab).assertExists()
    }

    @Test fun newDelayOpensTheSixBlocksAndTheirSheetsInOrder() {
        val world = openCase()
        val id = world.core.workspace.value.domainRecords.keys.single().substringAfter('/')
        assertTrue(Regex("^[0-7][0-9A-HJKMNP-TV-Z]{25}$").matches(id))
        val nodes = rule.onAllNodesWithTag("case-block").fetchSemanticsNodes()
        assertEquals(blocks, nodes.map { it.config[SemanticsProperties.Text].first().text })
        val missing = "Add the flight number, incident date, scheduled arrival, and actual arrival first."
        assertEquals(listOf("Not filled yet", "Not filled yet", missing, "No evidence yet", "Not filled yet", "No reminders due"),
            nodes.map { it.config[SemanticsProperties.Text].last().text })
        for (title in blocks) {
            rule.onNode(hasText(title) and hasClickAction()).performScrollTo().performClick()
            rule.onNodeWithTag("case-sheet").assertExists()
            rule.onNodeWithText(title).assertExists()
            if (title == "Verdict") rule.onNodeWithText(missing).assertExists()
            rule.onNodeWithText("Close").performClick()
        }
        rule.onNodeWithText("Back").performClick()
        rule.onNode(hasText("Flight number pending") and hasText("Date pending") and hasClickAction()).assertExists()
        rule.onNode(hasText("Draft") and hasClickAction()).performClick()
        rule.onNodeWithTag("case-screen").assertExists()
        assertEquals(1, world.core.workspace.value.domainRecords.size)
    }

    @Test fun answeredCasesAppearOnlyInDoneWithTheirFlightAndDate() {
        val world = openCase()
        val (path, draft) = world.core.workspace.value.domainRecords.entries.single()
        val answered = JsonObject(draft + mapOf(
            "state" to JsonPrimitive("answered"),
            "revision" to JsonPrimitive(2),
            "flight_no" to JsonPrimitive("ZZ123"),
            "incident_date" to JsonPrimitive("2026-11-02"),
            "sched_arrival" to JsonPrimitive("2026-11-02T11:00:00Z"),
            "actual_arrival" to JsonPrimitive("2026-11-02T17:20:00Z"),
        ))
        rule.runOnIdle { assertTrue(world.core.recordDomainChange(path, answered)) }
        rule.onNodeWithText("Back").performClick()
        rule.onNodeWithText("No open cases yet.").assertExists()
        rule.onNodeWithText("Done").performClick()
        val row = rule.onNode(hasText("ZZ123") and hasText("Answered") and hasClickAction())
        row.assertExists()
        rule.onNode(hasText("Nov 2, 2026") and hasClickAction()).assertExists()
        row.performClick()
        rule.onNodeWithTag("case-screen").assertExists()
    }

    @Test fun evidenceSavesAndListsTheNewestDateFirst() {
        val world = openCase()
        rule.onNode(hasText("Evidence") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithTag("evidence-date").performTextReplacement("2026-02-12")
        rule.onNodeWithTag("evidence-note").performTextReplacement("Gate board")
        rule.onNodeWithText("Add note").performClick()
        rule.waitUntil { world.core.workspace.value.domainRecords.keys.count { "/events/" in it } == 1 }
        rule.onNodeWithTag("evidence-date").performTextReplacement("2026-02-15")
        rule.onNodeWithTag("evidence-note").performTextReplacement("Boarding announced")
        rule.onNodeWithText("Add note").performClick()
        rule.waitUntil { world.core.workspace.value.domainRecords.keys.count { "/events/" in it } == 2 }
        val rows = rule.onAllNodesWithTag("evidence-entry").fetchSemanticsNodes()
        assertEquals(listOf("Boarding announced", "Gate board"), rows.map { it.config[SemanticsProperties.Text].last().text })
        assertEquals(2, world.core.workspace.value.domainRecords.keys.count { "/events/" in it })
    }

    @Test fun remindersSaveReceiptAndMoveTheAnsweredCaseToDone() {
        val world = openCase()
        val (path, draft) = world.core.workspace.value.domainRecords.entries.single()
        rule.runOnIdle {
            assertTrue(world.core.recordDomainChange(path, JsonObject(draft + mapOf(
                "flight_no" to JsonPrimitive("ZZ123"),
                "incident_date" to JsonPrimitive("2025-04-15"),
                "sched_arrival" to JsonPrimitive("2025-04-15T10:00:00Z"),
                "actual_arrival" to JsonPrimitive("2025-04-15T13:00:00Z"),
            ))))
        }
        rule.onNode(hasText("Reminders") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithTag("sent-on").performTextReplacement("2026-01-20")
        rule.onNodeWithText("Mark as sent").performScrollTo().performClick()
        rule.onNodeWithTag("received-on").performTextReplacement("2026-01-31")
        rule.onNodeWithText("Save received date").performScrollTo().performClick()
        rule.onNodeWithText("Mar 2, 2026").assertExists()
        rule.onNodeWithText("30 days after they got it").assertExists()
        rule.onNodeWithTag("answered-on").performTextReplacement("2026-03-02")
        rule.onNodeWithText("Mark answered").performScrollTo().performClick()
        assertEquals(JsonPrimitive("answered"), world.core.workspace.value.domainRecords.getValue(path)["state"])
        rule.onNodeWithText("Close").performClick()
        rule.onNodeWithText("Back").performClick()
        rule.onNodeWithText("Done").performClick()
        rule.onNode(hasText("Answered") and hasClickAction()).assertExists()
    }

    @Test fun rulePackShowsAllTwelveSourcedSections() {
        val world = DebugWorld(scope, online = false)
        Seed.workspace(world.core)
        rule.setContent { DelayDueApp(world.core) }
        rule.onNodeWithText("More").performClick()
        rule.onNode(hasText("Rule pack") and hasClickAction()).performScrollTo().performClick()
        assertEquals(12, rule.onAllNodesWithTag("rule-source").fetchSemanticsNodes().size)
        rule.onNodeWithText("Section 19(4)").assertExists()
    }

    @Test fun aLetterShowsTheVerdictAndMarksTheCaseSent() {
        val world = openCase()
        val (path, draft) = world.core.workspace.value.domainRecords.entries.single()
        rule.runOnIdle {
            assertTrue(world.core.recordDomainChange(path, JsonObject(draft + mapOf(
                "flight_no" to JsonPrimitive("ZZ123"),
                "incident_date" to JsonPrimitive("2026-11-23"),
                "sched_arrival" to JsonPrimitive("2026-11-23T11:00:00Z"),
                "actual_arrival" to JsonPrimitive("2026-11-23T17:20:00Z"),
                "told_days_before" to JsonPrimitive("14_or_less"),
                "carrier_size" to JsonPrimitive("large"),
                "chosen_class" to JsonPrimitive("control"),
                "booking_ref" to JsonPrimitive("QXBRTM"),
                "passenger_names" to JsonArray(listOf(JsonPrimitive("Ada Renter"))),
            ))))
        }
        rule.onNode(hasText("Letter") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithText("Write").performClick()
        rule.onNodeWithText("$700 in compensation under section 19", substring = true).assertExists()
        rule.onNodeWithTag("letter-sent-on").performScrollTo().performTextReplacement("2026-11-24")
        rule.onNodeWithText("Mark as sent").performScrollTo().performClick()
        val sent = world.core.workspace.value.domainRecords.getValue(path)
        assertEquals(JsonPrimitive("2026-11-24"), sent["sent_on"])
        assertEquals(JsonPrimitive("sent"), sent["state"])
    }

    @Test fun offlineLetterWithNoQuoteBlocksExport() {
        val world = openCase()
        rule.onNode(hasText("Letter") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithText("Write").performClick()
        rule.onNodeWithText("The app wrote a short letter for you.").assertExists()
        for (action in listOf("Copy", "Share", "PDF")) {
            rule.onNodeWithText(action).assertIsNotEnabled()
        }
        rule.onNodeWithText("Add the booking code on Flight.").assertExists()
        rule.onNodeWithText("Compensation request for booking [Booking code needed]").assertExists()
        rule.onNodeWithText("Open Flight").performScrollTo().performClick()
        rule.onNodeWithText("Save flight").assertExists()
        assertTrue(world.engine.calls.isEmpty())
    }

    // Booking paste is read only on this device, so with no on device model it cannot read and must say so.
    @Test fun pasteBookingWithNoOnDeviceModelSaysWhyAndLeavesTheFieldsToType() {
        openCase()
        rule.onNode(hasText("Flight") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithText("Paste booking").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithText(NO_MODEL_LINE).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText(NO_MODEL_LINE).assertExists()
        assertTrue(rule.onAllNodesWithText("Booking text").fetchSemanticsNodes().isEmpty())
        rule.onNodeWithText("Flight number").assertExists()
    }

    @Test fun photoAndBookingOfferTheDownloadWhenTheModelCanBeDownloaded() {
        openCase(DebugWorld(scope, online = false, device = FakeDeviceControl(DeviceStatus.DOWNLOADABLE)))
        rule.onNode(hasText("Airline's words") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithText("Photo").performClick()
        rule.onNodeWithText("Get the model").assertExists()
        rule.onNodeWithText("Close").performClick()
        rule.onNode(hasText("Flight") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithText("Paste booking").performClick()
        rule.onNodeWithText("Get the model").assertExists()
    }

    @Test fun bookingTimeoutShowsWhyAndLeavesTheFieldsToType() {
        val world = DebugWorld(scope, online = false,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(BOOKING_PASTE, error = "timeout")),
        )
        openCase(world)
        rule.onNode(hasText("Flight") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithText("Paste booking").performScrollTo().performClick()
        rule.onNodeWithContentDescription("Booking text").performScrollTo().performTextReplacement("Flight ZZ456")
        rule.onNodeWithText("Read paste").performScrollTo().performClick()

        rule.onNodeWithText("This device could not read it. Try again or type it.").assertExists()
        rule.onNodeWithContentDescription("Flight number").performScrollTo().performTextReplacement("ZZ123")
        rule.onNodeWithText("ZZ123").assertExists()
    }

    // A chosen chip shows a drawn check mark, not a letter in its words; the screen reader hears "Delay, selected".
    @Test fun aChosenChipShowsACheckMarkNotALetter() {
        openCase()
        rule.onNode(hasText("Flight") and hasClickAction()).performScrollTo().performClick()
        rule.onNode(hasText("Delay") and SemanticsMatcher.expectValue(SemanticsProperties.Selected, true))
            .assertTextEquals("Delay")
        val chosenChips = SemanticsMatcher.expectValue(SemanticsProperties.Selected, true) and
            SemanticsMatcher.expectValue(SemanticsProperties.Role, androidx.compose.ui.semantics.Role.RadioButton)
        rule.onAllNodesWithTag("chip-check", useUnmergedTree = true)
            .assertCountEquals(rule.onAllNodes(chosenChips).fetchSemanticsNodes().size)
        assertTrue(rule.onAllNodesWithText("v  ", substring = true).fetchSemanticsNodes().isEmpty())
    }

    private fun openCase(world: DebugWorld = DebugWorld(scope, online = false)): DebugWorld {
        Seed.workspace(world.core)
        rule.setContent { DelayDueApp(world.core) }
        rule.onNodeWithText("New delay").performClick()
        rule.onNodeWithTag("case-screen").assertExists()
        return world
    }
}

private const val NO_MODEL_LINE = "Reading a paste needs an on device model. Type the fields below."
