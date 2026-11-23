package com.midknightltd.delaydue.ui

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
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

    @Test fun newDelayOpensTheSixBlocksAndTheirSheetsInOrder() {
        val world = openCase()
        val id = world.core.workspace.value.domainRecords.keys.single().substringAfter('/')
        assertTrue(Regex("^[0-7][0-9A-HJKMNP-TV-Z]{25}$").matches(id))
        val nodes = rule.onAllNodesWithTag("case-block").fetchSemanticsNodes()
        assertEquals(blocks, nodes.map { it.config[SemanticsProperties.Text].first().text })
        val missing = "Add the flight number, incident date, scheduled arrival, and actual arrival first."
        assertEquals(blocks.map { if (it == "Verdict") missing else "Not filled yet" },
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

    private fun openCase(): DebugWorld {
        val world = DebugWorld(scope, online = false)
        Seed.workspace(world.core)
        rule.setContent { DelayDueApp(world.core) }
        rule.onNodeWithText("New delay").performClick()
        rule.onNodeWithTag("case-screen").assertExists()
        return world
    }
}
