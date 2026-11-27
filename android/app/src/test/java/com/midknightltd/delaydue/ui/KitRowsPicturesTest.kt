package com.midknightltd.delaydue.ui

import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.delaydue.data.MODEL_TEST
import com.midknightltd.delaydue.data.caseDefaults
import com.midknightltd.delaydue.data.answerEligibility
import com.midknightltd.delaydue.data.createCase
import com.midknightltd.delaydue.data.setCloudHelp
import com.midknightltd.delaydue.data.updateCase
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.PreviewPresenter
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertTrue

// Pictures for kit row 19 on Android: Try it and the claim letter, with an answer that holds markdown marks, at 320 and
// 390 dp, 200% text, light and dark. The folder is the kit.pictures property, so the same test can run on the old code.
@RunWith(RobolectricTestRunner::class)
class KitRowsPicturesTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val out = File(System.getProperty("kit.pictures") ?: "build/captures/kit-rows")

    @Before fun setUp() { TestShared.install(); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun save(name: String) {
        val bmp = rule.onRoot().captureToImage().asAndroidBitmap()
        val f = File(out, "$name.png")
        f.parentFile?.mkdirs()
        f.outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun tryIt(name: String) {
        val world = DebugWorld(
            scope,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature = MODEL_TEST, text = "1. **Circle**\n2. *Square*")),
        )
        rule.setContent { ProvideAppPalette { ScreensModel(world.core, onBack = {}) } }
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("gate-try").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("gate-try").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("try-answer").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("try-answer").performScrollTo()
        rule.waitForIdle()
        save("r19-android-try-$name")
    }

    private fun letter(name: String) {
        writeLetter("**I request** {{AMOUNT}} under section {{SECTION}}.\n* Delay: *long*\n{{NAME}}")
        rule.onAllNodesWithText("Ada Renter", substring = true)[0].performScrollTo()
        rule.waitForIdle()
        save("r19-android-letter-$name")
    }

    @Config(qualifiers = "w320dp-h568dp-notnight", fontScale = 2f)
    @Test fun longLetterStaysWithinTheSheet() {
        val paragraph = "I am writing about the delay on my flight and would appreciate a reply. "
        writeLetter(paragraph.repeat(10) + "I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}")
        val bounds = rule.onNodeWithTag("case-sheet").getUnclippedBoundsInRoot()
        val body = rule.onNodeWithText(paragraph.trim(), substring = true)
        for (item in listOf(body, rule.onNodeWithText("Edit"), rule.onNodeWithText("Copy"), rule.onNodeWithText("PDF"))) {
            item.performScrollTo()
            val itemBounds = item.getUnclippedBoundsInRoot()
            assertTrue(itemBounds.left >= bounds.left && itemBounds.right <= bounds.right)
        }
        val share = rule.onNodeWithText("Share").getUnclippedBoundsInRoot()
        assertTrue(share.left >= bounds.left && share.right <= bounds.right)
        rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.HorizontalScrollAxisRange), useUnmergedTree = true)
            .assertCountEquals(0)
    }

    private fun writeLetter(body: String) {
        val draft = buildJsonObject {
            put("subject", "**Claim** for {{BOOKING}}")
            put("body", body)
        }
        val world = DebugWorld(scope, signedIn = true, answers = listOf(FakeAnswer("f6_letter", text = draft.toString())))
        val core = world.core
        val id = runBlocking {
            core.start()
            core.answerEligibility(true, "CA")
            core.setCloudHelp(true)
            Seed.workspace(core)
            val workspaceId = core.workspace.value.record!!.id
            val id = core.createCase(workspaceId)!!
            core.updateCase(workspaceId, id) {
                JsonObject(it + flight() + buildJsonObject {
                    putJsonObject("device_read") {
                        put("class", "control"); put("quote", "Crew scheduling error"); put("side", "device")
                        put("model", "example"); put("at", core.now())
                    }
                    put("booking_ref", "QXBRTM")
                    put("passenger_names", JsonArray(listOf(JsonPrimitive("Ada Renter"))))
                })
            }!!
            core.whatGoesUp.presenter = PreviewPresenter { Decision.SEND }
            id
        }
        rule.setContent { DelayDueApp(core, Screen.Case(id, CaseSection.Letter)) }
        rule.waitUntil(5_000) { rule.onAllNodesWithText("Write").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText("Write").performScrollTo().performClick()
        rule.waitUntil(10_000) { rule.onAllNodesWithText("Ada Renter", substring = true).fetchSemanticsNodes().isNotEmpty() }
    }

    private fun flight() = JsonObject(caseDefaults.getValue("draft").jsonObject + buildJsonObject {
        put("flight_no", "ZZ123")
        put("incident_date", "2026-11-23")
        put("sched_arrival", "2026-11-23T11:00:00-05:00")
        put("actual_arrival", "2026-11-23T17:20:00-05:00")
        put("carrier_size", "large")
        put("told_days_before", "14_or_less")
        put("notice_text", "Crew scheduling error")
    })

    @Config(qualifiers = "w320dp-h760dp-notnight", fontScale = 2f) @Test fun try320Light() = tryIt("320-light")
    @Config(qualifiers = "w320dp-h760dp-night", fontScale = 2f) @Test fun try320Dark() = tryIt("320-dark")
    @Config(qualifiers = "w390dp-h760dp-notnight", fontScale = 2f) @Test fun try390Light() = tryIt("390-light")
    @Config(qualifiers = "w390dp-h760dp-night", fontScale = 2f) @Test fun try390Dark() = tryIt("390-dark")
    @Config(qualifiers = "w320dp-h760dp-notnight", fontScale = 2f) @Test fun letter320Light() = letter("320-light")
    @Config(qualifiers = "w320dp-h760dp-night", fontScale = 2f) @Test fun letter320Dark() = letter("320-dark")
    @Config(qualifiers = "w390dp-h760dp-notnight", fontScale = 2f) @Test fun letter390Light() = letter("390-light")
    @Config(qualifiers = "w390dp-h760dp-night", fontScale = 2f) @Test fun letter390Dark() = letter("390-dark")
}
