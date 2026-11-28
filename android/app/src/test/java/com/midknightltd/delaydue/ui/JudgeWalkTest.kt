package com.midknightltd.delaydue.ui

import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasTestTag
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.core.app.ActivityOptionsCompat
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.fakes.RoboCursor
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class JudgeWalkTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var selectedFile: Uri? = null
    private val picker = object : ActivityResultRegistryOwner {
        override val activityResultRegistry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(
                requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?,
            ) {
                dispatchResult(requestCode, assertNotNull(selectedFile))
                selectedFile = null
            }
        }
    }

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private fun see(text: String) = rule.onNodeWithText(text).assertExists()
    private fun waitFor(text: String) = rule.waitUntil(10_000) {
        rule.onAllNodesWithText(text).fetchSemanticsNodes().isNotEmpty()
    }
    private fun tap(text: String, scroll: Boolean = true) {
        val node = rule.onNode(hasText(text) and hasClickAction())
        // A step pinned in the bottom bar is outside the scroll, and is already on screen.
        val pinned = rule.onAllNodes(hasTestTag("bottom-action") and hasAnyDescendant(hasText(text))).fetchSemanticsNodes().isNotEmpty()
        if (scroll && !pinned) node.performScrollTo()
        node.performClick()
    }

    private fun field(label: String) = rule.onNodeWithContentDescription(label)
    private fun editable(label: String) =
        rule.onNode(hasText(label) and SemanticsMatcher.keyIsDefined(SemanticsProperties.EditableText))
    private fun put(label: String, value: String) = field(label).performScrollTo().performTextReplacement(value)
    private fun date(tag: String, value: String) = rule.onNodeWithTag(tag).performScrollTo().performTextReplacement(value)
    private fun closeCasePart() = tap("Close", scroll = false)
    private fun back() = tap("Back", scroll = false)
    private fun cases() = tap("Cases", scroll = false)
    private fun more() = tap("More", scroll = false)

    private val samples get() = checkNotNull(TestShared.dir.canonicalFile.parentFile).resolve("docs/judge")

    private fun chooseFile(button: String, uri: Uri) {
        rule.runOnIdle { selectedFile = uri }
        tap(button)
    }

    private fun tariffUri(): Uri {
        val uri = Uri.parse("content://practice.walk/practice-terms.txt")
        val resolver = shadowOf(rule.activity.contentResolver)
        resolver.setCursor(uri, RoboCursor().apply {
            setColumnNames(listOf(OpenableColumns.DISPLAY_NAME))
            setResults(arrayOf(arrayOf<Any>("practice-terms.txt")))
        })
        resolver.registerInputStreamSupplier(uri) { samples.resolve("practice-terms.txt").inputStream() }
        return uri
    }

    private fun sendPreview(world: DebugWorld, expectedText: String) {
        val send = rule.onNodeWithTag("up-send")
        rule.waitUntil(10_000) { rule.onAllNodesWithTag("up-send").fetchSemanticsNodes().isNotEmpty() }
        val text = assertNotNull(world.core.sheetFlow.value).payload.text
        assertTrue(expectedText in text)
        assertTrue(practiceName !in text && practiceCode !in text)
        if (expectedText == "\"amount\":700") {
            rule.onNodeWithText("Claim amount: $700", substring = true).assertExists()
            rule.onNodeWithText("delay_minutes", substring = true).assertDoesNotExist()
        }
        send.performScrollTo().performClick()
    }

    private fun sharedItem(mime: String, failure: String): Intent {
        val context = rule.activity
        val shadow = shadowOf(context)
        lateinit var chosen: Intent
        rule.waitUntil(10_000) {
            assertTrue(rule.onAllNodesWithText(failure).fetchSemanticsNodes().isEmpty(), failure)
            val next = shadow.nextStartedActivity ?: shadow.nextStartedActivityForResult?.intent ?: return@waitUntil false
            @Suppress("DEPRECATION")
            chosen = assertNotNull(next.getParcelableExtra<Intent>(Intent.EXTRA_INTENT))
            true
        }
        assertEquals(mime, chosen.type)
        return chosen
    }

    @Test
    fun judgeWalkAtPhoneSize() = walk()

    @Test @Config(qualifiers = "w1280dp-h800dp")
    fun judgeWalkAtDesktopSize() = walk()

    // 390 x 844 is the most common phone size. A case part shown as a small dialog never went idle here.
    @Test @Config(qualifiers = "w390dp-h844dp")
    fun judgeWalkAtCommonPhoneSize() = walk()

    private fun walk() {
        val rawNotice = "$practiceName\n$practiceCode\n$practiceReason"
        val booking = "ZZ123\n$practiceDay\n$practiceSchedule\n$practiceCode\n$practiceName"
        val world = judgeWorld(scope, answers = listOf(
            FakeAnswer(BOOKING_PASTE, match = booking, obj = buildJsonObject {
                put("flight_no", "ZZ123")
                put("date", practiceDay)
                put("sched_arrival", practiceSchedule)
                put("booking_ref", practiceCode)
                putJsonArray("names") { add(practiceName) }
            }),
            FakeAnswer(NOTICE_PHOTO, obj = buildJsonObject { put("text", rawNotice) }),
            FakeAnswer(NOTICE_REASON, obj = practiceReasonAnswer),
            FakeAnswer(SECOND_READER, obj = practiceReasonAnswer),
            FakeAnswer(LETTER_FEATURE, obj = buildJsonObject {
                put("subject", "Claim for {{BOOKING}}")
                put("body", "I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}")
            }),
            FakeAnswer(TARIFF_FEATURE, obj = buildJsonObject {
                putJsonArray("cards") { addJsonObject {
                    put("topic", "Receipts")
                    put("quote", practiceTariff)
                    put("page", JsonNull)
                } }
            }),
        ))
        val core = world.core
        rule.setContent {
            CompositionLocalProvider(LocalActivityResultRegistryOwner provides picker) { DelayDueApp(core) }
        }

        // 1. Take the tour.
        see("Know what the airline owes.")
        tap("Next", scroll = false)
        see("Works in airplane mode.")
        tap("Next", scroll = false)
        see("Claim on time.")
        tap("Start", scroll = false)

        // 2. Set up and get ready to work offline.
        rule.onNodeWithText("Canada").assertIsSelected()
        rule.onNodeWithText("CAD").assertIsSelected()
        tap("Start")
        see("No open cases yet.")
        more()
        rule.onNodeWithTag("more-sync").performScrollTo().performClick().assertIsOff()
        tap("On device model")
        waitFor("Ready. Works with no signal.")
        rule.runOnIdle { world.setOnline(false) }
        see("Offline")
        back()
        cases()

        // 3. Start a case and save the flight.
        tap("New delay")
        tap("Flight")
        tap("Paste booking")
        put("Booking text", booking)
        tap("Read paste")
        field("Flight number").assertTextEquals("ZZ123")
        field("Incident date").assertTextEquals(practiceDay)
        // The arrival field shows an invisible break after the date (large fonts); the value it stores is unchanged.
        field("Scheduled arrival").assert(SemanticsMatcher.expectValue(SemanticsProperties.InputText, AnnotatedString(practiceSchedule)))
        field("Booking reference").assertTextEquals(practiceCode)
        field("Passenger names").assertTextEquals(practiceName)
        rule.onAllNodesWithText("Read from your paste").assertCountEquals(5)
        rule.onNodeWithText("Delay").assertIsSelected()
        put("Actual arrival", practiceArrival)
        tap("Large")
        tap("14 days or less before departure")
        tap("Save flight")
        rule.onNodeWithTag("case-sheet").assertDoesNotExist()
        val id = core.workspace.value.domainRecords.keys.single().substringAfter('/')

        // 4. Read the notice picture and check the verdict.
        tap("Airline's words")
        put("Notice text", "Typed notice")
        chooseFile("Photo", Uri.fromFile(samples.resolve("notice.png")))
        waitFor("Use photo words")
        field("Notice text").assertTextEquals("Typed notice")
        tap("Use photo words")
        rule.waitUntil(10_000) {
            field("Notice text").fetchSemanticsNode().config[SemanticsProperties.EditableText].text == rawNotice
        }
        tap("Confirm and read")
        waitFor("Under section 19 this pays $700.")
        see("6 h 20 min late")
        see("Claim by Nov 22, 2027")
        tap("Why")
        see("Section 19(1)")
        for (amount in listOf("$125", "$250", "$500")) {
            rule.onNodeWithText("$amount, if the arrival", substring = true).assertExists()
        }
        assertEquals(listOf(BOOKING_PASTE, NOTICE_PHOTO, NOTICE_REASON), world.engine.calls.map { it.spec.feature })
        assertTrue(runBlocking { core.env.jobStore.all() }.isEmpty())
        closeCasePart()

        // 5. Keep dated evidence.
        tap("Evidence")
        date("evidence-date", practiceDay)
        rule.onNodeWithTag("evidence-note").performScrollTo().performTextReplacement("Gate board showed the delay.")
        tap("Add note")
        waitFor("Gate board showed the delay.")
        chooseFile("Add photo", Uri.fromFile(samples.resolve("notice.png")))
        waitFor("Save photo")
        tap("Save photo")
        rule.waitUntil(10_000) { core.workspace.value.evidence(id).size == 2 }
        // The photo is decoded in the background, so wait for it to be drawn.
        rule.waitUntil(10_000) {
            rule.onAllNodesWithContentDescription("Evidence photo", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithContentDescription("Evidence photo", useUnmergedTree = true).assertExists()
        closeCasePart()

        // 6. Get back online and turn on Cloud help.
        rule.runOnIdle { world.setOnline(true) }
        more()
        tap("Cloud help")
        rule.onNodeWithTag("more-cloud-continue").performScrollTo().performClick()
        tap("Yes")
        rule.onNodeWithTag("country-CA").performScrollTo().performClick()
        tap("Continue")
        assertTrue(core.cloudOpen())
        cases()
        tap("ZZ123")

        // 7. Ask for a second reading.
        tap("Verdict")
        tap("Second reader")
        sendPreview(world, practiceReason)
        waitFor("Readers agree")
        see("Under section 19 this pays $700.")
        closeCasePart()

        // 8. Write and check a claim letter.
        tap("Letter")
        tap("Write")
        sendPreview(world, "\"amount\":700")
        waitFor("Edit")
        editable("Letter subject").assertTextContains("Claim for $practiceCode")
        editable("Letter body").assertTextContains("I request $700 under section 19(1).\n$practiceName")
        tap("Edit")
        val edited = "Please review my claim for $700 under section 19(1).\n$practiceName"
        editable("Letter body").performScrollTo().performTextReplacement(edited)
        tap("Done")
        closeCasePart()
        tap("Letter")
        editable("Letter body").assertTextContains(edited)
        tap("Copy")
        see("Letter copied.")
        rule.onNodeWithText("PDF").assertIsEnabled()
        tap("Share")
        val share = sharedItem("text/plain", "Could not share the letter.")
        assertEquals(edited, share.getStringExtra(Intent.EXTRA_TEXT))
        assertEquals("Claim for $practiceCode", share.getStringExtra(Intent.EXTRA_SUBJECT))
        closeCasePart()

        // 9. Load a tariff and open a card.
        more()
        tap("Rule pack")
        see("Canada Air Passenger Protection Regulations")
        chooseFile("Load your airline's tariff", tariffUri())
        waitFor("Review tariff text")
        see("Tariff file selected")
        rule.onNodeWithText("practice-terms.txt").assertDoesNotExist()
        tap("Review tariff text")
        sendPreview(world, practiceTariff)
        waitFor("Receipts")
        tap("Receipts")
        see(practiceTariff)
        back()
        back()

        // 10. Check what was sent.
        tap("Ledger")
        for (feature in listOf(BOOKING_PASTE, NOTICE_PHOTO, NOTICE_REASON)) {
            rule.onNodeWithTag("ledger-$feature-device").assertTextEquals("1")
        }
        for (feature in listOf(SECOND_READER, LETTER_FEATURE, TARIFF_FEATURE)) {
            rule.onNodeWithTag("ledger-$feature-cloud").assertTextEquals("1")
        }
        val calls = world.engine.calls.filter { it.spec.mode == Mode.ONLY_IN_CLOUD }
        assertEquals(listOf(SECOND_READER, LETTER_FEATURE, TARIFF_FEATURE), calls.map { it.spec.feature })
        assertTrue(calls.none { practiceCode in it.prompt || practiceName in it.prompt || it.hadImage })
        back()
        cases()
        tap("ZZ123")

        // 11. Track the sent date and the date an answer is due.
        tap("Reminders")
        date("sent-on", "2026-11-23")
        tap("Mark as sent")
        date("received-on", "2026-11-24")
        tap("Save received date")
        see("Dec 24, 2026")
        tap("Add to calendar")
        val exports = rule.activity.cacheDir.resolve("export")
        var calendar = ""
        rule.waitUntil(10_000) {
            calendar = exports.listFiles { file -> file.extension == "ics" }?.singleOrNull()?.readText().orEmpty()
            "END:VCALENDAR" in calendar
        }
        assertTrue("DTSTART;VALUE=DATE:20271122" in calendar)
        assertTrue("DTSTART;VALUE=DATE:20261224" in calendar)

        // 12. Mark the case answered and find it under Done.
        date("answered-on", "2026-11-25")
        tap("Mark answered")
        see("Answered on Nov 25, 2026")
        closeCasePart()
        back()
        see("No open cases yet.")
        tap("Done")
        rule.onNode(hasText("ZZ123") and hasText("Answered") and hasClickAction()).assertExists()
    }
}
