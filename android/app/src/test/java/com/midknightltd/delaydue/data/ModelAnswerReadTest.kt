package com.midknightltd.delaydue.data

import android.graphics.Bitmap
import android.graphics.Color
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.LetterDraft
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.PreviewPresenter
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class ModelAnswerReadTest {
    @BeforeTest fun setup() = TestShared.install()

    private fun fenced(json: String, after: String = "\nDone.") = "Here it is:\n```json\n$json\n```$after"

    private fun world(scope: CoroutineScope, feature: String, texts: List<String>, device: Boolean = false, online: Boolean = true) =
        DebugWorld(scope, signedIn = true, online = online,
            device = FakeDeviceControl(if (device) DeviceStatus.AVAILABLE else DeviceStatus.UNAVAILABLE),
            world = FakeWorld(deviceAvailable = device),
            config = mutableMapOf(
                "cloud_enabled" to "true",
                "cloud_allowed_countries" to Core.remoteDefaults.getValue("cloud_allowed_countries"),
            ),
            answers = texts.mapIndexed { i, text -> FakeAnswer(feature, text = text, times = if (i == texts.lastIndex) 0 else 1) })

    private fun Core.enableCloud() {
        answerEligibility(true, "CA")
        setCloudHelp(true)
        whatGoesUp.presenter = PreviewPresenter { Decision.SEND }
    }

    private suspend fun Core.flight(): Pair<String, JsonObject> {
        Seed.workspace(this)
        val workspaceId = workspace.value.record!!.id
        val id = assertNotNull(createCase(workspaceId))
        val record = assertNotNull(updateCase(workspaceId, id) { current ->
            JsonObject(current + buildJsonObject {
                put("flight_no", "ZZ123")
                put("incident_date", "2026-11-23")
                put("sched_arrival", "2026-11-23T11:00:00-05:00")
                put("actual_arrival", "2026-11-23T17:20:00-05:00")
                put("carrier_size", "large")
                put("told_days_before", "14_or_less")
            })
        })
        return workspaceId to record
    }

    @Test fun bookingReadsFencedObjectsAndKeepsGoodFields() = runTest {
        val booking = """{"flight_no":"ZZ123","names":["Ada Renter"]}"""
        val world = world(backgroundScope, BOOKING_PASTE, listOf(
            fenced(booking), fenced(booking, ""), """{"flight_no":"ZZ123","names":[42]}""",
        ), device = true)
        val core = world.core
        core.start()
        assertEquals(booking, core.readBooking("ZZ123 Ada Renter")?.toString())
        assertEquals(booking, core.readBooking("ZZ123 Ada Renter")?.toString())
        assertEquals("""{"flight_no":"ZZ123"}""", core.readBooking("ZZ123 Ada Renter")?.toString())
        assertEquals(3, world.engine.calls.size)
    }

    @Test fun messyPhoneBookingReads() = runTest {
        val fixtures = Shared.element("fixtures/messy-reads.json").jsonArray
        for (row in fixtures.map { it.jsonObject }.filter {
            it.caseField("id").startsWith("booking") && it.caseField("id") !in separateBookingIds
        }) {
            checkBookingReply(backgroundScope, row)
        }
    }

    private val separateBookingIds = listOf(
        "booking_paste-02", "booking_paste-05", "booking_paste-07",
        "booking_paste-new-02", "booking_paste-new-08",
        "booking_event_date-booked-after-stop", "booking_event_date-booked-on-new-line",
        "booking_event_date-booked-weekday", "booking_event_date-booked-on-weekday",
        "booking_event_date-issued-weekday", "booking_event_date-sent-at-time",
        "booking_event_date-printed-time-and-weekday", "booking_event_date-dated-weekday-and-time",
        "booking_event_date-booked-by-phone",
    )

    @Test fun bookingDropsTheBookedDateAfterAFullStop() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-booked-after-stop")
    }

    @Test fun bookingDropsTheBookedDateOnItsOwnLine() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-booked-on-new-line")
    }

    @Test fun bookingDropsTheBookedDateAfterAWeekday() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-booked-weekday")
    }

    @Test fun bookingDropsTheBookedDateAfterOnAndAWeekday() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-booked-on-weekday")
    }

    @Test fun bookingDropsTheIssuedDateAfterAWeekday() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-issued-weekday")
    }

    @Test fun bookingDropsTheSentDateAfterATime() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-sent-at-time")
    }

    @Test fun bookingDropsThePrintedDateAfterATimeAndWeekday() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-printed-time-and-weekday")
    }

    @Test fun bookingDropsTheDatedDateAfterAWeekdayAndTime() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-dated-weekday-and-time")
    }

    @Test fun bookingKeepsTheFlightDateWhenBookedByPhone() = runTest {
        checkBookingReply(backgroundScope, "booking_event_date-booked-by-phone")
    }

    @Test fun bookingLinesUseTheFlightPrintedOnTheBooking() = runTest {
        checkBookingReply(backgroundScope, "booking_paste-02")
    }

    @Test fun bookingLinesKeepTheDateAndDropActualArrival() = runTest {
        checkBookingReply(backgroundScope, "booking_paste-05")
    }

    @Test fun bookingLinesDropAnUnclearDate() = runTest {
        checkBookingReply(backgroundScope, "booking_paste-07")
    }

    @Test fun bookingLinesKeepFrenchArrival() = runTest {
        checkBookingReply(backgroundScope, "booking_paste-new-02")
    }

    @Test fun bookingLinesKeepSpanishWrittenDate() = runTest {
        checkBookingReply(backgroundScope, "booking_paste-new-08")
    }

    private suspend fun checkBookingReply(scope: CoroutineScope, id: String) {
        val row = Shared.element("fixtures/messy-reads.json").jsonArray
            .map { it.jsonObject }.single { it.caseField("id") == id }
        checkBookingReply(scope, row)
    }

    private suspend fun checkBookingReply(scope: CoroutineScope, row: JsonObject) {
        val id = row.caseField("id")
        val world = world(scope, BOOKING_PASTE, listOf(row.caseField("raw")), device = true)
        world.core.start()
        var omitted = emptyList<String>()
        val answer = world.core.readBooking(row.caseField("input"), onOmitted = { omitted = it })
        assertEquals(row["expected"].takeUnless { it == JsonNull }, answer, id)
        assertEquals(row["leftOut"]?.jsonArray.orEmpty().map { it.jsonPrimitive.content }, omitted, id)
    }

    @Test fun messyPhoneNoticeQuotes() = runTest {
        val fixtures = Shared.element("fixtures/messy-reads.json").jsonArray
        for (row in fixtures.map { it.jsonObject }.filter { it.caseField("id").startsWith("notice") }) {
            val world = world(backgroundScope, NOTICE_REASON, listOf(row.caseField("raw")), device = true)
            val core = world.core
            core.start()
            val (workspaceId, record) = core.flight()
            val id = record.caseField("id")
            assertTrue(core.confirmNotice(workspaceId, id, row.caseField("input")))
            val answer = core.workspace.value.domainRecords.getValue("cases/$id").caseRead("device_read")
            assertEquals(row["expected"].takeUnless { it == JsonNull },
                answer?.let { JsonObject(it.filterKeys { key -> key == "class" || key == "quote" }) }, row.caseField("id"))
        }
    }

    @Test fun photoReadsFencedObjectsAndRefusesInvalidFields() = runTest {
        val notice = """{"text":"FLlGHT ZX2O4\nArrive 2O:15"}"""
        val world = world(backgroundScope, NOTICE_PHOTO, listOf(
            fenced(notice), fenced(notice, ""), """{"text":"Crew scheduling error","extra":true}""", "{}",
        ), device = true)
        val core = world.core
        core.start()
        val photo = Bitmap.createBitmap(intArrayOf(Color.WHITE, Color.BLACK), 2, 1, Bitmap.Config.ARGB_8888)
        try {
            assertEquals("FLlGHT ZX2O4\nArrive 2O:15", core.readNoticePhoto(photo))
            assertEquals("FLlGHT ZX2O4\nArrive 2O:15", core.readNoticePhoto(photo))
            assertNull(core.readNoticePhoto(photo))
            assertNull(core.readNoticePhoto(photo))
            assertEquals(4, world.engine.calls.size)
            world.engine.calls.forEach { call ->
                assertTrue(call.prompt.contains("character for character"), call.prompt)
                assertTrue(call.prompt.contains("keep O and 0 distinct"), call.prompt)
            }
        } finally {
            photo.recycle()
        }
    }

    @Test fun blankAndNearlyBlankPhotosNeverCallTheReader() = runTest {
        val world = world(backgroundScope, NOTICE_PHOTO, listOf("""{"text":"Invented departures board"}"""), device = true)
        world.core.start()
        for (pixels in listOf(intArrayOf(Color.WHITE), intArrayOf(Color.WHITE, Color.rgb(247, 248, 249)))) {
            val photo = Bitmap.createBitmap(pixels, pixels.size, 1, Bitmap.Config.ARGB_8888)
            try {
                assertNull(world.core.readNoticePhoto(photo))
                assertTrue(world.engine.calls.isEmpty())
            } finally {
                photo.recycle()
            }
        }
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    @Test fun unansweredPhotoStopsAtTheDeadline() = runTest {
        val world = world(backgroundScope, NOTICE_PHOTO, emptyList(), device = true)
        world.engine.script(FakeAnswer(NOTICE_PHOTO, text = """{"text":"Late answer"}""", delayMs = 60_000))
        world.core.start()
        val photo = Bitmap.createBitmap(intArrayOf(Color.WHITE, Color.BLACK), 2, 1, Bitmap.Config.ARGB_8888)
        try {
            val started = testScheduler.currentTime
            assertNull(world.core.readNoticePhoto(photo))
            assertEquals(15_000L, testScheduler.currentTime - started)
            assertEquals(NOTICE_PHOTO, world.engine.calls.single().spec.feature)
        } finally {
            photo.recycle()
        }
    }

    @Test fun deviceReasonReadsFencedObjectsAndRefusesAnUnknownClass() = runTest {
        checkReasonReads(backgroundScope, NOTICE_REASON, "device_read")
    }

    @Test fun secondReaderReadsFencedObjectsAndRefusesAnUnknownClass() = runTest {
        checkReasonReads(backgroundScope, SECOND_READER, "cloud_read")
    }

    private suspend fun checkReasonReads(scope: CoroutineScope, feature: String, field: String) {
        val quote = "Crew scheduling error"
        val answer = """{"class":"control","quote":"$quote"}"""
        val examples = listOf(fenced(answer) to "control", fenced(answer, "") to "control",
            """{"class":"unknown","quote":"$quote"}""" to null)
        for ((reply, expected) in examples) {
            val world = world(scope, feature, listOf(reply), device = feature == NOTICE_REASON)
            val core = world.core
            core.start()
            val (workspaceId, record) = core.flight()
            val id = record.caseField("id")
            fun current() = core.workspace.value.domainRecords.getValue("cases/$id")
            // Confirm with cloud help closed, then request the second reader directly.
            assertTrue(core.confirmNotice(workspaceId, id, quote))
            if (feature == SECOND_READER) {
                core.enableCloud()
                core.requestSecond(workspaceId, current())
            }
            assertTrue(world.engine.calls.any { it.spec.feature == feature })
            assertEquals(expected, current().caseRead(field)?.caseText("class"), reply)
        }
    }

    @Test fun letterReadsFencedObjectsAndRefusesAMissingField() = runTest {
        val draft = LetterDraft("Claim for {{BOOKING}}", "I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}")
        val answer = buildJsonObject {
            put("subject", draft.subject)
            put("body", draft.body)
        }
        val invalid = JsonObject(answer - "body")
        val world = world(backgroundScope, LETTER_FEATURE, listOf(
            fenced(answer.toString()), fenced(answer.toString(), ""), invalid.toString(), invalid.toString(),
        ))
        val core = world.core
        core.start()
        core.enableCloud()
        val (workspaceId, record) = core.flight()
        assertEquals(WrittenLetter(draft, false), core.writeLetter(workspaceId, record))
        assertEquals(WrittenLetter(draft, false), core.writeLetter(workspaceId, record))
        assertEquals(WrittenLetter(null, true), core.writeLetter(workspaceId, record))
        assertEquals(4, world.engine.calls.size)
    }

    @Test fun tariffWrapsBareAndFencedListsAndStillChecksTheCardSchema() = runTest {
        val quote = "Keep the receipt."
        val list = """[{"topic":"Receipts","quote":"$quote","page":null}]"""
        val broken = """[{"topic":"Receipts","quote":"$quote"}]"""
        val examples = listOf(
            list to true,
            fenced(list) to true,
            fenced("""{"cards":$list}""", "") to true,
            fenced(broken) to false,
            """{"cards":$broken}""" to false,
        )
        for ((reply, valid) in examples) {
            val world = world(backgroundScope, TARIFF_FEATURE, listOf(reply), online = false)
            val core = world.core
            Seed.workspace(core)
            core.enableCloud()
            assertTrue(core.queueTariff(TariffFile(quote, "terms.txt")))
            assertEquals(JobStatus.WAITING, core.env.jobStore.all().single().status)
            world.setOnline(true)
            core.onSignal()
            val job = core.env.jobStore.all().single()
            assertEquals(1, world.engine.calls.size)
            val cards = core.workspace.value.tariffCards()
            if (valid) {
                assertEquals(JobStatus.DONE, job.status, reply)
                assertEquals("1:0", job.result)
                assertEquals(quote, cards.single().caseField("quote"))
                assertEquals("Receipts", cards.single().caseField("topic"))
                assertEquals(JsonNull, cards.single()["page"])
            } else {
                assertEquals(JobStatus.FAILED, job.status, reply)
                assertEquals("bad_output", job.lastError)
                assertTrue(cards.isEmpty())
            }
        }
    }
}
