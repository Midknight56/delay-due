package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.LetterSlots
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.logic.fillLetter
import com.midknightltd.delaydue.logic.remindersIcs
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PreviewPresenter
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class CaseReviewTest {
    @BeforeTest fun setup() = TestShared.install()

    @Test fun bothReadersAreRegisteredWithTheRequiredModes() = runTest {
        val core = DebugWorld(backgroundScope).core
        assertEquals(Mode.PREFER_ON_DEVICE, core.router.feature("notice_reason").mode)
        assertEquals(Mode.ONLY_IN_CLOUD, core.router.feature("second_reader").mode)
    }

    @Test fun claimLetterDropsTheMarkdownMarks() = runTest {
        val draft = buildJsonObject {
            put("subject", "**Claim** for {{BOOKING}}")
            put("body", "**I request** {{AMOUNT}} under section {{SECTION}}.\n* Delay: *long*\n{{NAME}}")
        }
        val world = DebugWorld(backgroundScope, signedIn = true, answers = listOf(
            FakeAnswer("f6_letter", text = draft.toString(), times = 1),
            FakeAnswer("f6_letter", text = JsonObject(draft + ("extra" to JsonPrimitive(true))).toString()),
        ))
        val core = world.core
        assertEquals(Mode.PREFER_IN_CLOUD, core.router.feature("f6_letter").mode)
        assertEquals("cloud_models_heavy", core.modelKeyOf("f6_letter"))
        core.start()
        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        Seed.workspace(core)
        val workspaceId = core.workspace.value.record!!.id
        val id = core.createCase(workspaceId)!!
        val path = "cases/$id"
        val flight = flight()
        val read = JsonObject(flight.getValue("device_read").jsonObject + buildJsonObject {
            put("model", "example")
            put("at", core.now())
        })
        val record = assertNotNull(core.updateCase(workspaceId, id) {
            JsonObject(it + flight + buildJsonObject {
                put("device_read", read)
                put("notice_text", "Crew scheduling error\nBoarding started later.")
                put("booking_ref", "QXBRTM")
                put("passenger_names", JsonArray(listOf(JsonPrimitive("Ada Renter"))))
            })
        })
        var shown = ""
        assertTrue(core.whatGoesUp.deny.findings(Payload("f6_letter", "Call 555-010-2211")).contains("phone"))
        core.whatGoesUp.presenter = PreviewPresenter { shown = it.text; Decision.SEND }
        val written = core.writeLetter(workspaceId, record)
        val letter = fillCaseLetter(record, written.draft)
        assertEquals("Claim for QXBRTM", letter.subject)
        assertTrue("I request \$700 under section 19(1).\n• Delay: long\nAda Renter" in letter.body, letter.body)
        assertFalse('*' in letter.subject + letter.body, letter.subject + letter.body)
    }

    // Seen in the 25 Nov film: "According to the pack_name Canada Air Passenger Protection Regulations".
    @Test fun claimLetterThatCopiesAFactNameIsTheShortLetter() = runTest {
        val draft = buildJsonObject {
            put("subject", "Claim for {{BOOKING}}")
            put("body", "According to the pack_name Canada Air Passenger Protection Regulations I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}")
        }
        val world = DebugWorld(backgroundScope, signedIn = true, answers = listOf(
            FakeAnswer("f6_letter", text = draft.toString()),
        ))
        val core = world.core
        core.start()
        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        Seed.workspace(core)
        val workspaceId = core.workspace.value.record!!.id
        val id = core.createCase(workspaceId)!!
        val flight = flight()
        val read = JsonObject(flight.getValue("device_read").jsonObject + buildJsonObject {
            put("model", "example")
            put("at", core.now())
        })
        val record = assertNotNull(core.updateCase(workspaceId, id) {
            JsonObject(it + flight + buildJsonObject {
                put("device_read", read)
                put("notice_text", "Crew scheduling error\nBoarding started later.")
                put("booking_ref", "QXBRTM")
                put("passenger_names", JsonArray(listOf(JsonPrimitive("Ada Renter"))))
            })
        })
        core.whatGoesUp.presenter = PreviewPresenter { Decision.SEND }
        assertEquals(WrittenLetter(null, true), core.writeLetter(workspaceId, record))
        assertEquals(2, world.engine.calls.size)
    }

    @Test fun claimLetterUsesTheHeavyCloudModels() = runTest {
        val draft = buildJsonObject {
            put("subject", "Claim for {{BOOKING}}")
            put("body", "I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}\n\$900. Section 19(1).")
        }
        val world = DebugWorld(backgroundScope, signedIn = true, answers = listOf(
            FakeAnswer("f6_letter", text = draft.toString(), times = 1),
            FakeAnswer("f6_letter", text = JsonObject(draft + ("extra" to JsonPrimitive(true))).toString()),
        ))
        val core = world.core
        assertEquals(Mode.PREFER_IN_CLOUD, core.router.feature("f6_letter").mode)
        assertEquals("cloud_models_heavy", core.modelKeyOf("f6_letter"))
        core.start()
        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        Seed.workspace(core)
        val workspaceId = core.workspace.value.record!!.id
        val id = core.createCase(workspaceId)!!
        val path = "cases/$id"
        val flight = flight()
        val read = JsonObject(flight.getValue("device_read").jsonObject + buildJsonObject {
            put("model", "example")
            put("at", core.now())
        })
        val record = assertNotNull(core.updateCase(workspaceId, id) {
            JsonObject(it + flight + buildJsonObject {
                put("device_read", read)
                put("notice_text", "Crew scheduling error\nBoarding started later.")
                put("booking_ref", "QXBRTM")
                put("passenger_names", JsonArray(listOf(JsonPrimitive("Ada Renter"))))
            })
        })
        var shown = ""
        assertTrue(core.whatGoesUp.deny.findings(Payload("f6_letter", "Call 555-010-2211")).contains("phone"))
        core.whatGoesUp.presenter = PreviewPresenter { shown = it.text; Decision.SEND }
        val written = core.writeLetter(workspaceId, record)
        assertFalse(written.short, "Cloud preview shown: ${shown.isNotEmpty()}. Model calls: ${world.engine.calls.size}.")
        assertContains(shown, "The rules are the Canada Air Passenger Protection Regulations.")
        assertContains(shown, "Do not use dashes between words or numbers in the subject or body.")
        assertFalse("pack_name" in shown)
        val facts = Json.parseToJsonElement(shown.substringAfter("Use only these facts: ").substringBefore(". Keep the slots")).jsonObject
        assertEquals(buildJsonObject {
            put("flight_no", "ZZ123")
            put("date", "2026-11-23")
            put("delay_minutes", 380)
            put("class", "within the airline's control and not required for safety")
            put("quote", "Crew scheduling error")
            put("amount", 700)
            put("sections", JsonArray(listOf(JsonPrimitive("19(1)"))))
        }, facts)
        assertTrue(listOf("Ada Renter", "QXBRTM", "Boarding started later").none { it in shown })
        assertEquals(shown, world.engine.calls.single().prompt)
        assertEquals(shown, core.whatGoesUp.log.last("f6_letter")?.text)
        val letter = fillCaseLetter(record, written.draft)
        assertTrue(letter.canExport)
        assertEquals("Claim for QXBRTM", letter.subject)
        assertContains(letter.body, "\$700 under section 19(1).\nAda Renter")
        assertEquals(1, Regex("19\\(1\\)").findAll(letter.body).count())
        assertFalse("\$900" in letter.body)
        val missing = fillCaseLetter(JsonObject(record - "booking_ref"), written.draft)
        assertEquals(listOf("BOOKING"), missing.unfilledSlots)
        assertFalse(missing.canExport)

        assertTrue(core.saveReminder(workspaceId, id, ReminderEdit.Sent, "2026-11-24"))
        val write = assertIs<Core.CloudRecord.Ok>(core.cloudRecord("uid-test", path))
        assertEquals(JsonPrimitive("2026-11-24"), write.data["sent_on"])
        assertEquals(JsonPrimitive("sent"), write.data["state"])
        assertTrue(listOf("Ada Renter", "QXBRTM", "I request", "Claim for").none { it in write.data.toString() })

        assertEquals(WrittenLetter(null, true), core.writeLetter(workspaceId, record))
        core.whatGoesUp.presenter = PreviewPresenter { Decision.NOT_NOW }
        assertEquals(WrittenLetter(null, true), core.writeLetter(workspaceId, record))
        world.setOnline(false)
        assertEquals(WrittenLetter(null, true), core.writeLetter(workspaceId, record))
        assertEquals(3, world.engine.calls.size)
    }

    @Test fun blankDraftHasNoArrivalMathOrDeadline() {
        val verdict = caseVerdict(caseDefaults.getValue("draft").jsonObject)
        assertNull(verdict.minutes)
        assertNull(verdict.deadline)
    }

    @Test fun savedFlightAndReasonGiveAmountAndDeadline() {
        val verdict = caseVerdict(flight())
        assertEquals(380L, verdict.minutes)
        assertEquals(listOf(700), verdict.amount?.amounts)
        assertEquals("2027-11-22", verdict.deadline?.date)
        val amount = assertNotNull(verdict.amount)
        val letter = fillLetter(null, LetterSlots("Sample Person", "Q4H7T2", "$" + amount.amounts.single(), amount.section))
        assertTrue(letter.canExport && letter.body.contains("$700"))
        val calendar = remindersIcs("sample", assertNotNull(verdict.deadline).date, null, "2026-11-23T12:00:00.000Z")
        assertTrue(assertNotNull(calendar).contains("DTSTART;VALUE=DATE:20271122"))
    }

    @Test fun differentReadersNeedAPickAndAgreementUsesOne() {
        val flight = flight()
        val cloud = JsonObject(flight.getValue("device_read").jsonObject + ("side" to JsonPrimitive("cloud")))
        assertEquals("agree", caseVerdict(JsonObject(flight + ("cloud_read" to cloud))).comparison)
        val differ = JsonObject(flight + ("cloud_read" to JsonObject(cloud + ("class" to JsonPrimitive("safety")))))
        assertEquals("differ", caseVerdict(differ).comparison)
        assertNull(caseVerdict(differ).amount)
        assertEquals(listOf(700), caseVerdict(JsonObject(differ + ("chosen_class" to JsonPrimitive("control")))).amount?.amounts)
    }

    @Test fun personalLinesAreRemovedBeforePreparingThePreview() {
        val record = JsonObject(flight() + mapOf(
            "booking_ref" to JsonPrimitive("Q4H7T2"),
            "passenger_names" to JsonArray(listOf(JsonPrimitive("Sample Person"))),
        ))
        val clean = scrubNotice("Sample Person\nQ4H7T2\nBooking code ABCDEF\nCrew scheduling error", record)
        assertEquals("Crew scheduling error", clean)
    }

    private val ownCase by lazy {
        JsonObject(flight() + mapOf(
            "booking_ref" to JsonPrimitive("Q4H7T2"),
            "passenger_names" to JsonArray(listOf(JsonPrimitive("Mira Venn"))),
        ))
    }

    @Test fun oneLinePhotoCopyKeepsTheReasonAsItsOwnLine() {
        assertEquals("Practice delay notice\nCrew scheduling error",
            scrubNotice("Practice delay notice Mira Venn Q4H7T2 Crew scheduling error", ownCase))
    }

    @Test fun oneLineCutCoversSurnameFirstOtherCasesAndMarkOnlyPieces() {
        assertEquals("Practice delay notice\nCrew scheduling error",
            scrubNotice("Practice delay notice VENN, mira q4h7t2 Crew scheduling error", ownCase))
        assertEquals("Crew scheduling error", scrubNotice("Mira Venn - Q4H7T2 - Crew scheduling error", ownCase))
    }

    @Test fun nameWordsAreCutOnlyAtWordEnds() {
        val other = JsonObject(flight() + ("passenger_names" to JsonArray(listOf(JsonPrimitive("Al Bo")))))
        assertEquals("Alpha weather system closed the runway", scrubNotice("Alpha weather system closed the runway", other))
        assertEquals("", scrubNotice("Q4H7T2X Crew scheduling error", ownCase))
    }

    @Test fun aQuoteNeverJoinsWordsFromBothSidesOfACut() {
        val text = scrubNotice("Practice delay notice Mira Venn Q4H7T2 Crew scheduling error", ownCase)
        assertTrue(quoteFits("control", "Crew scheduling error", text))
        assertFalse(quoteFits("control", "notice Crew scheduling error", text))
    }

    @Test fun oneLineWithOnlyTheCodeAndNameLeavesNoReason() {
        val notice = scrubNotice("Mira Venn Q4H7T2", ownCase)
        assertEquals("", notice)
        val verdict = caseVerdict(JsonObject(ownCase + mapOf("notice_text" to JsonPrimitive(notice), "device_read" to JsonNull)))
        assertNull(verdict.reason)
        assertNull(verdict.amount)
    }

    @Test fun cloudWriteLeavesOutBookingDetails() = runTest {
        val world = DebugWorld(backgroundScope, signedIn = true)
        Seed.workspace(world.core)
        val core = world.core
        val workspace = core.workspace.value.record!!.id
        val id = core.createCase(workspace)!!
        val path = "cases/$id"
        val draft = core.workspace.value.domainRecords.getValue(path)
        val local = assertNotNull(core.updateCase(workspace, id) { JsonObject(draft + mapOf(
            "booking_ref" to JsonPrimitive("Q4H7T2"),
            "passenger_names" to JsonArray(listOf(JsonPrimitive("Sample Person"))),
        )) })
        assertTrue("booking_ref" in local && "passenger_names" in local)
        val write = assertIs<Core.CloudRecord.Ok>(core.cloudRecord("uid-test", path))
        assertFalse("booking_ref" in write.data)
        assertFalse("passenger_names" in write.data)
        for (field in listOf("flight_no", "incident_date", "sched_arrival", "actual_arrival")) {
            assertEquals(JsonNull, write.data[field], field)
        }
    }

    @Test fun noReaderRunsForADelayWithoutActualArrival() = runTest {
        val world = DebugWorld(backgroundScope,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            signedIn = true, answers = listOf(
                FakeAnswer(NOTICE_REASON, text = """{"class":"control","quote":"Crew scheduling error"}"""),
                FakeAnswer(SECOND_READER, text = """{"class":"control","quote":"Crew scheduling error"}"""),
            ))
        val core = world.core
        core.start()
        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        core.whatGoesUp.presenter = PreviewPresenter { Decision.SEND }
        Seed.workspace(core)
        val workspace = core.workspace.value.record!!.id
        val id = core.createCase(workspace)!!
        val saved = assertNotNull(core.updateCase(workspace, id) {
            JsonObject(it + (flight() - setOf("notice_text", "device_read")) + ("actual_arrival" to JsonNull))
        })
        assertTrue(core.confirmNotice(workspace, id, "Crew scheduling error"))
        val current = core.workspace.value.domainRecords.getValue("cases/$id")
        core.requestSecond(workspace, current)
        assertEquals("draft", saved.caseField("state"))
        assertEquals("draft", current.caseField("state"))
        assertNull(caseVerdict(current).amount)
        assertEquals(0, world.engine.calls.size)
        assertEquals(0, core.env.jobStore.all().size)
    }

    @Test fun cancellationWithNoNewBookingCanReachVerdict() = runTest {
        val core = DebugWorld(backgroundScope).core
        Seed.workspace(core)
        val workspace = core.workspace.value.record!!.id
        val id = core.createCase(workspace)!!
        val saved = assertNotNull(core.updateCase(workspace, id) {
            JsonObject(it + (flight() - setOf("device_read")) + mapOf(
                "incident_type" to JsonPrimitive("cancellation"),
                "chosen_class" to JsonPrimitive("control"),
                "actual_arrival" to JsonNull,
            ))
        })
        assertEquals("verdict", saved.caseField("state"))
    }

    @Test fun refusalRetriesThenQuotaKeepsTheFirstAnswer() = runTest {
        val world = DebugWorld(backgroundScope,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            signedIn = true, answers = listOf(
                FakeAnswer(NOTICE_REASON, text = """{"class":"control","quote":"Different words"}""", times = 1),
                FakeAnswer(NOTICE_REASON, text = """{"class":"control","quote":"Crew scheduling error"}"""),
                FakeAnswer(SECOND_READER, error = "rate_limited", http = 429),
            ))
        val core = world.core
        core.start()
        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        Seed.workspace(core)
        val workspace = core.workspace.value.record!!.id
        val id = core.createCase(workspace)!!
        fun current() = core.workspace.value.domainRecords.getValue("cases/$id")
        core.updateCase(workspace, id) {
            JsonObject(it + (flight() - setOf("device_read", "notice_text")) + mapOf(
                "booking_ref" to JsonPrimitive("Q4H7T2"),
                "passenger_names" to JsonArray(listOf(JsonPrimitive("Sample Person"))),
            ))
        }
        val raw = "Sample Person\nQ4H7T2\nCrew scheduling error"
        assertTrue(core.confirmNotice(workspace, id, raw))
        assertEquals(2, world.engine.calls.count { it.spec.feature == NOTICE_REASON })
        core.whatGoesUp.presenter = PreviewPresenter { payload ->
            assertTrue(payload.text.contains("Crew scheduling error"))
            assertFalse(payload.text.contains("Sample Person") || payload.text.contains("Q4H7T2"))
            Decision.SEND
        }
        core.requestSecond(workspace, current())
        val call = world.engine.calls.single { it.spec.feature == SECOND_READER }
        assertFalse(call.prompt.contains("Sample Person") || call.prompt.contains("Q4H7T2"))
        val job = core.env.jobStore.all().single()
        assertEquals("rate_limited", job.lastError)
        assertTrue(job.status in waitingReaderStates)
        assertEquals(listOf(700), caseVerdict(current()).amount?.amounts)
        assertNull(current().caseRead("cloud_read"))
    }

    private fun flight() = JsonObject(caseDefaults.getValue("draft").jsonObject + buildJsonObject {
        put("flight_no", "ZZ123")
        put("incident_date", "2026-11-23")
        put("sched_arrival", "2026-11-23T11:00:00-05:00")
        put("actual_arrival", "2026-11-23T17:20:00-05:00")
        put("carrier_size", "large")
        put("told_days_before", "14_or_less")
        put("notice_text", "Crew scheduling error")
        putJsonObject("device_read") {
            put("class", "control")
            put("quote", "Crew scheduling error")
            put("side", "device")
        }
    })
}
