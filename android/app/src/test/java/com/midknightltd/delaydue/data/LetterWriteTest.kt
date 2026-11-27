package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.S
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.PreviewPresenter
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class LetterWriteTest {
    @BeforeTest fun setup() = TestShared.install()

    @Test fun keepsAHyphenatedWordAfterReplacingTheHyphen() =
        keepsLetter("This is a follow-up about my on-time arrival.", "This is a follow up about my on time arrival.")

    @Test fun keepsAnEmDashAfterReplacingItWithAComma() =
        keepsLetter("My flight arrived late\u2014please review my claim.", "My flight arrived late, please review my claim.")

    @Test fun keepsAnEnDashAfterReplacingItWithAComma() =
        keepsLetter("My flight arrived late \u2013 please review my claim.", "My flight arrived late, please review my claim.")

    @Test fun cleansSpacedDashesInTheSubjectAndBody() = runTest {
        for (dash in listOf('-', '\u2010', '\u2011', '\u2012', '\u2013', '\u2014', '\u2015')) {
            val (world, written) = write(letter(
                opening = "The flight was on 2026-11-23 ${dash}Booking {{BOOKING}}${dash} with code Q4H7T2. Gate 12 $dash 14.",
                subject = "Compensation Claim for Flight ZZ123 on 2026-11-23 $dash Booking Reference {{BOOKING}}",
            ))
            assertFalse(written.short)
            val draft = assertNotNull(written.draft)
            assertEquals("Compensation Claim for Flight ZZ123 on 2026-11-23, Booking Reference {{BOOKING}}", draft.subject)
            assertContains(draft.body, "The flight was on 2026-11-23, Booking {{BOOKING}}, with code Q4H7T2. Gate 12, 14.")
            assertEquals(1, world.engine.calls.size)
        }
    }

    @Test fun keepsAMixedCaseSlot() = keepsLetter(section = "{{Section}}")

    @Test fun keepsASlotInSingleBraces() = keepsLetter(section = "{SECTION}")

    @Test fun keepsASlotInSquareBrackets() = keepsLetter(section = "[SECTION]")

    @Test fun keepsPlainControlAndSafetyWording() =
        keepsLetter("The delay was within the airline's control and not required for safety.")

    @Test fun keepsPlainOutsideWording() =
        keepsLetter("The delay was outside the airline's control.")

    @Test fun retriesAnUnknownSlot() = retries(letter(section = "{{RULE}}"), "unknown_slot")

    @Test fun retriesAMissingSlot() = retries(letter(section = "the regulations"), "missing_slot")

    @Test fun retriesABareAmountInPlaceOfItsSlot() = retries(letter(amount = "700"), "missing_slot")

    @Test fun retriesAStrayBrace() = retries(letter("My flight arrived late}."), "unknown_slot")

    @Test fun retriesABlankSubject() = retries(letter("My flight arrived late. {{BOOKING}}", subject = "   "), "empty")

    @Test fun sendsPlainWordsForEachDelayClass() {
        val words = mapOf(
            "control" to "within the airline's control and not required for safety",
            "safety" to "within the airline's control but required for safety",
            "outside" to "outside the airline's control",
            "not_stated" to "no reason stated",
        )
        fun facts(reason: String?) = letterFacts(buildJsonObject {
            put("incident_type", "delay")
            put("chosen_class", reason)
        })
        val actual = words.keys.associateWith { reason ->
            facts(reason).caseText("class")
        }
        assertEquals(words, actual)
        assertNull(facts(null).caseText("class"))
    }

    @Test fun retriesAControlCodeInTheBody() =
        retries(letter("My delay of 380 minutes was in the control class."), "forbidden")

    @Test fun retriesASafetyCodeInTheSubject() =
        retries(letter(subject = "SAFETY class for {{BOOKING}}"), "forbidden")

    @Test fun retriesAnOutsideCodeInTheBody() =
        retries(letter("My delay was in the outside class."), "forbidden")

    @Test fun retriesANotStatedCodeInTheSubject() =
        retries(letter(subject = "Reason not_stated for {{BOOKING}}"), "forbidden")

    @Test fun retriesACodeAfterClass() =
        retries(letter("The delay was class control."), "forbidden")

    @Test fun retriesACodeAfterClassWithAColon() =
        retries(letter("The report said class: control."), "forbidden")

    @Test fun retriesACodeInParentheses() =
        retries(letter("My flight arrived late (control)."), "forbidden")

    @Test fun retriesACodeInSquareBrackets() =
        retries(letter("My flight arrived late [control]."), "forbidden")

    @Test fun retriesACodeInSingleQuotes() =
        retries(letter("The report said 'safety'."), "forbidden")

    @Test fun retriesACodeInDoubleQuotes() =
        retries(letter("The report said \"outside\"."), "forbidden")

    @Test fun retriesACodeInCurlyQuotes() =
        retries(letter("The report said “outside”."), "forbidden")

    @Test fun fallsBackAfterTwoRawClassCodes() = runTest {
        val (world, written, sent) = write(
            letter("My delay was in the control class."),
            letter("My delay was in the safety class."),
            letter("Please review my claim."),
        )
        assertEquals(WrittenLetter(null, true), written)
        assertEquals(listOf(sent, sent), world.engine.calls.map { it.prompt })
        assertEquals(listOf("forbidden", "forbidden"), reasons(world))
    }

    @Test fun fallsBackToOnlyTheBuiltInLetterAfterTwoRejections() = runTest {
        val (world, written, sent) = write(
            letter("Please reply to my first request.", "{RULE}"),
            letter("Please reply to my second request.", "[RULE]"),
            letter("Please review my claim."),
        )
        assertEquals(WrittenLetter(null, true), written)
        assertEquals(listOf(sent, sent), world.engine.calls.map { it.prompt })
        assertEquals(listOf("unknown_slot", "unknown_slot"), reasons(world))
    }

    @Test fun usesPlainWordsForTheShortLetterNotice() {
        assertEquals("The app wrote a short letter for you.", S("letter.short"))
    }

    private fun keepsLetter(
        opening: String = "My flight arrived late.",
        cleaned: String = opening,
        section: String = "{{SECTION}}",
    ) = runTest {
        val (world, written) = write(letter(opening, section))
        assertFalse(written.short)
        assertContains(assertNotNull(written.draft).body, "$cleaned I request {{AMOUNT}} under section {{SECTION}}.")
        assertEquals(1, world.engine.calls.size)
        assertTrue(reasons(world).isEmpty())
    }

    private fun retries(rejected: JsonObject, reason: String) = runTest {
        val accepted = letter("Please review the delay on my flight.")
        val (world, written, sent) = write(rejected, accepted)
        assertFalse(written.short)
        assertEquals(accepted.caseField("body"), assertNotNull(written.draft).body)
        assertEquals(listOf(sent, sent), world.engine.calls.map { it.prompt })
        assertEquals(listOf(reason), reasons(world))
    }

    private fun reasons(world: DebugWorld) = world.core.telemetry.events.value
        .filter { it.name == "check_reject" && it.params["feature"] == LETTER_FEATURE }
        .map { it.params["reason"] }

    private suspend fun TestScope.write(vararg letters: JsonObject): Triple<DebugWorld, WrittenLetter, String> {
        val world = DebugWorld(backgroundScope, signedIn = true, answers = letters.map {
            FakeAnswer(LETTER_FEATURE, text = it.toString(), times = 1)
        })
        val core = world.core
        core.start()
        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        Seed.workspace(core)
        val workspaceId = core.workspace.value.record!!.id
        val id = core.createCase(workspaceId)!!
        val record = core.workspace.value.domainRecords.getValue("cases/$id")
        val shown = mutableListOf<String>()
        core.whatGoesUp.presenter = PreviewPresenter { shown += it.text; Decision.SEND }
        val written = core.writeLetter(workspaceId, record)
        return Triple(world, written, shown.single())
    }

    private fun letter(
        opening: String = "My flight arrived late.",
        section: String = "{{SECTION}}",
        subject: String = "Claim for booking {{BOOKING}}",
        amount: String = "{{AMOUNT}}",
    ) = buildJsonObject {
        put("subject", subject)
        put("body", "Hello,\n\n$opening I request $amount under section $section.\n\nThank you,\n{{NAME}}")
    }
}
