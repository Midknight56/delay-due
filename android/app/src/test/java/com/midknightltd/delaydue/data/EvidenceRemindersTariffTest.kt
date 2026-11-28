package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.logic.remindersIcs
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.PreviewPresenter
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Before
import org.junit.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class EvidenceRemindersTariffTest {
    @Before fun resources() = TestShared.install()

    @Test fun photoStaysInDeviceStorageThroughSyncAndTariffReading() = runTest {
        val text = "Keep the receipt."
        val world = DebugWorld(this, online = false, signedIn = true, answers = listOf(FakeAnswer(
            feature = TARIFF_FEATURE,
            match = text,
            text = """
                {"cards":[{"topic":"**Receipts**","quote":"Keep the receipt.","page":1},
                {"topic":"Fees","quote":"Pay a fee.","page":2},{"topic":"Heading","quote":"[Page 2]","page":2},
                {"topic":"","quote":"","page":null}]}
            """.trimIndent(),
        )))
        val core = world.core
        Seed.workspace(core)
        val workspaceId = core.workspace.value.record!!.id
        val caseId = assertNotNull(core.createCase(workspaceId))
        val photo = "private-image-bytes".encodeToByteArray()
        assertTrue(core.addEvidence(workspaceId, caseId, "2026-01-31", "Gate board", photo))
        val event = core.workspace.value.evidence(caseId).single()
        assertContentEquals(photo, core.evidencePhoto(event))

        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        world.config["cloud_allowed_countries"] = Core.remoteDefaults.getValue("cloud_allowed_countries")
        var preview = ""
        core.whatGoesUp.presenter = PreviewPresenter {
            preview = it.text
            assertTrue(it.attachments.isEmpty())
            Decision.SEND
        }
        assertTrue(core.queueTariff(TariffFile("\u000C$text", "terms.pdf", paged = true)))
        assertEquals(JobStatus.WAITING, world.env.jobStore.all().single().status)
        assertTrue(world.engine.calls.isEmpty())

        world.setOnline(true)
        core.onSignal()
        val job = world.env.jobStore.all().single()
        assertEquals(JobStatus.DONE, job.status)
        assertEquals("1:3", job.result)
        val card = core.workspace.value.tariffCards().single()
        assertEquals(text, card.caseField("quote"))
        // A model's markdown marks go from the topic it names; the quote stays the tariff's own words.
        assertEquals("Receipts", card.caseField("topic"))
        assertEquals("2", card.caseField("page"))
        val call = world.engine.calls.single()
        assertEquals(Mode.ONLY_IN_CLOUD, call.spec.mode)
        assertEquals(preview, call.prompt)
        assertFalse(call.hadImage)
        assertEquals(0, call.pdfBytes)
        assertFalse("private-image-bytes" in call.prompt || "terms.pdf" in call.prompt)
        val remote = assertNotNull(world.account.read("users/uid-test/workspaces/$workspaceId/cases/$caseId/events/${event.caseField("id")}"))
        assertEquals(event - "photo_local_id", remote)
    }

    @Test fun savedReceiptControlsMonthEndAndCalendarBytes() = runTest {
        val core = DebugWorld(this, online = false).core
        Seed.workspace(core)
        val workspaceId = core.workspace.value.record!!.id
        val caseId = assertNotNull(core.createCase(workspaceId))
        val path = "cases/$caseId"
        fun row() = core.workspace.value.domainRecords.getValue(path)
        assertEquals("none", caseReminders(row(), "2026-02-16").state)
        assertFalse(core.saveReminder(workspaceId, caseId, ReminderEdit.Sent, "2026-01-20"))
        assertTrue(core.recordDomainChange(path, JsonObject(row() + mapOf(
            "flight_no" to JsonPrimitive("ZZ123"),
            "incident_date" to JsonPrimitive("2025-04-15"),
            "sched_arrival" to JsonPrimitive("2025-04-15T10:00:00Z"),
            "actual_arrival" to JsonPrimitive("2025-04-15T13:00:00Z"),
        ))))
        assertTrue(core.saveReminder(workspaceId, caseId, ReminderEdit.Sent, "2026-01-20"))
        assertEquals("2026-01-20", row().receiptDate())
        assertTrue(core.saveReminder(workspaceId, caseId, ReminderEdit.Received, "2026-01-31"))
        assertEquals(CaseReminders("2026-04-14", "2026-03-02", "soon"), caseReminders(row(), "2026-02-16"))
        assertEquals("overdue", caseReminders(row(), "2026-03-03").state)
        val stamp = core.now()
        assertEquals(remindersIcs(caseId, "2026-04-14", "2026-03-02", stamp), caseCalendar(row(), stamp))
        assertTrue(core.saveReminder(workspaceId, caseId, ReminderEdit.Answered, "2026-03-02"))
        assertEquals("answered", row().caseField("state"))
        assertEquals("none", caseReminders(row(), "2026-03-03").state)
        assertFalse(core.saveReminder(workspaceId, caseId, ReminderEdit.Received, "2026-03-03"))
        assertTrue(core.saveReminder(workspaceId, caseId, ReminderEdit.Received, "2026-01-29"))
        assertEquals("answered", row().caseField("state"))
        assertEquals("2026-01-29", row().receiptDate())
    }
}
