package com.midknightltd.delaydue.ui

import android.graphics.Bitmap
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

internal const val practiceDay = "2026-11-23"
internal const val practiceName = "Mira Venn"
internal const val practiceCode = "Q4H7T2"
internal const val practiceReason = "Crew scheduling error"
internal const val practiceTariff = "Keep the receipt."
internal const val practiceSchedule = "2026-11-23T11:00:00-05:00"
internal const val practiceArrival = "2026-11-23T17:20:00-05:00"

internal val practiceReasonAnswer = buildJsonObject {
    put("class", "control")
    put("quote", practiceReason)
}

internal fun judgeWorld(scope: CoroutineScope, online: Boolean = true, answers: List<FakeAnswer> = emptyList()) =
    DebugWorld(scope, online = online, answers = answers, today = "2026-11-24",
        device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
        config = mutableMapOf("cloud_enabled" to "true", "cloud_allowed_countries" to """["US","CA","AU","NZ","JM"]"""))

@RunWith(RobolectricTestRunner::class)
@OptIn(ExperimentalCoroutinesApi::class)
class JudgeWalkBadTest {
    @Before fun install() = TestShared.install()

    private data class PracticeCase(val world: DebugWorld, val workspace: String, val id: String) {
        val core get() = world.core
        fun record() = core.workspace.value.domainRecords.getValue("cases/$id")
    }

    private suspend fun TestScope.practiceCase(arrived: Boolean = true): PracticeCase {
        val world = judgeWorld(backgroundScope, answers = listOf(FakeAnswer(NOTICE_REASON, obj = practiceReasonAnswer)))
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.setSync(false)
        val workspace = assertNotNull(core.workspace.value.record).id
        val id = assertNotNull(core.createCase(workspace))
        assertNotNull(core.updateCase(workspace, id) { original ->
            JsonObject(original + buildJsonObject {
                put("flight_no", "ZZ123")
                put("incident_date", practiceDay)
                put("sched_arrival", practiceSchedule)
                put("actual_arrival", if (arrived) JsonPrimitive(practiceArrival) else JsonNull)
                put("carrier_size", "large")
                put("told_days_before", "14_or_less")
                put("booking_ref", practiceCode)
                putJsonArray("passenger_names") { add(practiceName) }
            })
        })
        return PracticeCase(world, workspace, id)
    }

    private fun Core.enableCloud() {
        answerEligibility(true, "CA")
        setCloudHelp(true)
        assertTrue(cloudOpen())
    }

    @Test fun missingArrivalSkipsTheReader() = runTest {
        val flight = practiceCase(arrived = false)
        assertTrue(flight.core.confirmNotice(flight.workspace, flight.id, practiceReason))
        assertEquals("Add the actual arrival first.", verdictMissingLine(flight.record()))
        assertNull(caseVerdict(flight.record()).amount)
        assertTrue(flight.world.engine.calls.isEmpty(), "The device reader ran with the arrival missing.")
        assertTrue(flight.core.env.jobStore.all().isEmpty())
    }

    @Test fun unreadablePhotoReturnsNoWords() = runTest {
        val world = judgeWorld(backgroundScope, online = false, answers = listOf(
            FakeAnswer(NOTICE_PHOTO, obj = buildJsonObject { put("text", "   ") }),
        ))
        val photo = Bitmap.createBitmap(2, 2, Bitmap.Config.ARGB_8888)
        try {
            assertNull(world.core.readNoticePhoto(photo), "A blank reading must ask for typed words.")
            assertEquals(NOTICE_PHOTO, world.engine.calls.single().spec.feature)
            assertTrue(world.engine.calls.single().hadImage)
        } finally {
            photo.recycle()
        }
    }

    @Test fun noSignalWaitsForApprovalAfterReconnect() = runTest {
        val flight = practiceCase()
        val (world, workspace, id) = flight
        val core = world.core
        core.enableCloud()
        assertTrue(core.confirmNotice(workspace, id, practiceReason))
        world.setOnline(false)
        var asked = 0
        core.whatGoesUp.presenter = {
            asked++
            Decision.NOT_NOW
        }
        core.requestSecond(workspace, flight.record())
        assertEquals(0, asked, "Review must wait for a connection.")
        val queued = core.env.jobStore.all().single()
        assertEquals(JobStatus.WAITING, queued.status)
        assertFalse(queued.approved)
        assertEquals(1, world.engine.calls.size)
        world.setOnline(true)
        core.onSignal()
        runCurrent()
        assertEquals(1, asked)
        assertTrue(core.env.jobStore.all().isEmpty())
        assertNull(flight.record().caseRead("cloud_read"))
        assertEquals(700, caseVerdict(flight.record()).amount?.amounts?.single())
        assertEquals(1, world.engine.calls.size)
    }

    @Test fun cloudHelpOffUsesTheShortLetter() = runTest {
        val flight = practiceCase()
        val core = flight.core
        assertTrue(core.confirmNotice(flight.workspace, flight.id, practiceReason))
        core.enableCloud()
        core.setCloudHelp(false)
        var asked = 0
        core.whatGoesUp.presenter = { asked++; Decision.NOT_NOW }
        val letter = core.writeLetter(flight.workspace, flight.record())
        assertEquals(0, asked, "Cloud help is off, so writing must stay here.")
        assertTrue(letter.short)
        assertContains(fillCaseLetter(flight.record(), letter.draft).body, "$700")
        assertEquals(listOf(NOTICE_REASON), flight.world.engine.calls.map { it.spec.feature })
        assertTrue(core.env.jobStore.all().isEmpty())
    }

    @Test fun sendCheckHoldsTariffWithSavedBookingCode() = runTest {
        val flight = practiceCase()
        val core = flight.core
        core.enableCloud()
        var asked = 0
        core.whatGoesUp.presenter = { asked++; Decision.NOT_NOW }
        val file = TariffFile("$practiceTariff\nReference ${practiceCode.lowercase()}.", "practice-terms.txt", paged = false)
        assertFailsWith<PersonalDataLeak> { core.queueTariff(file) }
        assertEquals(0, asked, "The tariff must be held before it can be offered for sending.")
        assertTrue(core.env.jobStore.all().isEmpty())
        assertTrue(flight.world.engine.calls.isEmpty())
    }
}
