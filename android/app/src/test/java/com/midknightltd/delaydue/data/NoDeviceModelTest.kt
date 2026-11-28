package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.PreviewPresenter
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

// Pixel walk, 24 Nov 2026: a phone with no on device model, Cloud help on, "Confirm and read" made no model call and
// the Verdict said "Cannot tell". Most judges' phones and every browser have no on device model, so with Cloud help on
// the cloud reader starts by itself (What goes up still asks first).
@RunWith(RobolectricTestRunner::class)
class NoDeviceModelTest {
    @BeforeTest fun setup() = TestShared.install()

    private val reasonAnswer = buildJsonObject { put("class", "control"); put("quote", "Crew scheduling error") }

    private fun world(scope: CoroutineScope) = DebugWorld(scope, signedIn = true,
        device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false),
        answers = listOf(FakeAnswer(SECOND_READER, obj = reasonAnswer)),
        config = mutableMapOf(
            "cloud_enabled" to "true",
            "cloud_allowed_countries" to Core.remoteDefaults.getValue("cloud_allowed_countries"),
        ))

    private suspend fun caseWithFlight(core: Core, cloudHelp: Boolean): Pair<String, String> {
        core.start()
        if (cloudHelp) {
            core.answerEligibility(true, "CA")
            core.setCloudHelp(true)
        }
        Seed.workspace(core)
        val workspace = core.workspace.value.record!!.id
        val id = core.createCase(workspace)!!
        core.updateCase(workspace, id) {
            JsonObject(it + caseDefaults.getValue("draft").jsonObject + buildJsonObject {
                put("flight_no", "ZZ123")
                put("incident_date", "2026-11-23")
                put("sched_arrival", "2026-11-23T11:00:00-05:00")
                put("actual_arrival", "2026-11-23T17:20:00-05:00")
                put("carrier_size", "large")
                put("told_days_before", "14_or_less")
            })
        }
        return workspace to id
    }

    @Test fun cloudHelpOnStartsTheCloudReaderAfterConfirmAndRead() = runTest {
        val w = world(backgroundScope)
        val core = w.core
        val (workspace, id) = caseWithFlight(core, cloudHelp = true)
        var asks = 0
        core.whatGoesUp.presenter = PreviewPresenter { payload ->
            asks++
            assertTrue("Crew scheduling error" in payload.text)
            Decision.SEND
        }
        assertFalse(core.deviceReady)
        assertTrue(core.cloudOpen())
        assertTrue(core.confirmNotice(workspace, id, "Crew scheduling error"))
        repeat(5) { testScheduler.runCurrent() }
        assertEquals(1, asks)
        assertEquals(0, w.engine.calls.count { it.spec.feature == NOTICE_REASON })
        assertEquals(1, w.engine.calls.count { it.spec.feature == SECOND_READER })
        val record = core.workspace.value.domainRecords.getValue("cases/$id")
        assertEquals("control", record.caseRead("cloud_read")?.caseText("class"))
        assertFalse(core.cannotReadHere())
    }

    @Test fun notNowSendsNothingAndLeavesNoWaitingJob() = runTest {
        val w = world(backgroundScope)
        val core = w.core
        val (workspace, id) = caseWithFlight(core, cloudHelp = true)
        var asks = 0
        core.whatGoesUp.presenter = PreviewPresenter { asks++; Decision.NOT_NOW }
        assertTrue(core.confirmNotice(workspace, id, "Crew scheduling error"))
        repeat(5) { testScheduler.runCurrent() }
        assertEquals(1, asks)
        assertTrue(w.engine.calls.isEmpty())
        assertTrue(core.env.jobStore.all().isEmpty())
        assertNull(core.workspace.value.domainRecords.getValue("cases/$id").caseRead("cloud_read"))
    }

    @Test fun cloudHelpOffAsksNothingAndSaysWhy() = runTest {
        val w = world(backgroundScope)
        val core = w.core
        val (workspace, id) = caseWithFlight(core, cloudHelp = false)
        var asks = 0
        core.whatGoesUp.presenter = PreviewPresenter { asks++; Decision.SEND }
        assertTrue(core.confirmNotice(workspace, id, "Crew scheduling error"))
        repeat(5) { testScheduler.runCurrent() }
        assertEquals(0, asks)
        assertTrue(w.engine.calls.isEmpty())
        assertTrue(core.cannotReadHere())
    }
}
