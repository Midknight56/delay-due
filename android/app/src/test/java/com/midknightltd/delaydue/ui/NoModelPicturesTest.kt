package com.midknightltd.delaydue.ui

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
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

// A phone with no on device model: with Cloud help on, What goes up opens right after Confirm and read; with Cloud
// help off, the Verdict says why it cannot tell. Pictures at 390 dp, light and dark.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NoModelPicturesTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private fun confirm(cloudHelp: Boolean, cloudEnabled: Boolean = true): DebugWorld {
        val world = DebugWorld(scope, signedIn = true, today = "2026-11-24",
            device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false),
            answers = listOf(FakeAnswer(SECOND_READER, obj = buildJsonObject { put("class", "control"); put("quote", "Crew scheduling error") })),
            config = mutableMapOf(
                "cloud_enabled" to cloudEnabled.toString(),
                "cloud_allowed_countries" to Core.remoteDefaults.getValue("cloud_allowed_countries"),
            ))
        val core = world.core
        runBlocking {
            core.start()
            if (cloudHelp) { core.answerEligibility(true, "CA"); core.setCloudHelp(true) }
        }
        Seed.workspace(core)
        rule.setContent { DelayDueApp(core) }
        rule.onNodeWithText("New delay").performClick()
        rule.onNodeWithTag("case-screen").assertExists()
        val (path, draft) = core.workspace.value.domainRecords.entries.single()
        rule.runOnIdle {
            kotlin.test.assertTrue(core.recordDomainChange(path, JsonObject(draft + buildJsonObject {
                put("revision", 2)
                put("flight_no", "ZZ123")
                put("incident_date", "2026-11-23")
                put("sched_arrival", "2026-11-23T11:00:00-05:00")
                put("actual_arrival", "2026-11-23T17:20:00-05:00")
                put("carrier_size", "large")
                put("told_days_before", "14_or_less")
            })))
        }
        rule.onNode(hasText("Airline's words") and hasClickAction()).performScrollTo().performClick()
        rule.onNodeWithContentDescription("Notice text").performScrollTo().performTextReplacement("Crew scheduling error")
        rule.onNodeWithText("Confirm and read").performClick()
        return world
    }

    private fun whatGoesUp(name: String) {
        confirm(cloudHelp = true)
        rule.waitUntil(10_000) { rule.onAllNodesWithTag("up-send").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText("Crew scheduling error", substring = true).assertExists()
        CaptureKit.save(rule, "no-model/$name")
    }

    private fun cloudOff(name: String) {
        confirm(cloudHelp = false)
        val words = "No model on this device. Pick the class, or turn on Cloud help."
        rule.waitUntil(10_000) { rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty() }
        rule.onAllNodesWithTag("up-send").assertCountEquals(0)
        CaptureKit.save(rule, "no-model/$name")
    }

    // Release walk, 25 Nov 2026: with Cloud help on but the cloud closed (no settings check yet, as on a first open in
    // airplane mode), the Verdict said "turn on Cloud help", which was already on.
    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun cloudOnButClosedSaysItCannotRunYet() {
        confirm(cloudHelp = true, cloudEnabled = false)
        val words = "No model on this device, and Cloud help cannot run yet. Pick the class, or see why on More."
        rule.waitUntil(10_000) { rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty() }
        rule.onAllNodesWithText("turn on Cloud help", substring = true).assertCountEquals(0)
        rule.onAllNodesWithTag("up-send").assertCountEquals(0)
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun whatGoesUpLight() = whatGoesUp("what-goes-up-after-confirm-390-light")
    @Config(qualifiers = "w390dp-h844dp-night") @Test fun whatGoesUpDark() = whatGoesUp("what-goes-up-after-confirm-390-dark")
    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun cloudOffLight() = cloudOff("verdict-cloud-off-390-light")
    @Config(qualifiers = "w390dp-h844dp-night") @Test fun cloudOffDark() = cloudOff("verdict-cloud-off-390-dark")
}
