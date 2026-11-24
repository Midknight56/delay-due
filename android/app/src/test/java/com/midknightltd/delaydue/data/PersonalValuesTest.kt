package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.After
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertIs
import kotlin.test.assertTrue

class PersonalValuesTest {
    private val rentalKey = "rentals/rental-test"
    private val renterPrompt = "Contact Sample Renter."
    private val rental = buildJsonObject {
        put("id", "rental-test")
        put("renter", "Sample Renter")
    }
    private val savedBill = StoreJson.decodeFromString<PrivateData>(
        """{"records":{"bills/bill-test":{"customer_name":"Ada Renter","details":[{"account_number":" 40021187 "},[" Q ",24,true,null]]}}}"""
    )

    @After fun resetTables() {
        TestShared.install()
        Shared.clear()
    }

    private suspend fun TestScope.start(
        fields: String,
        savedRental: JsonObject? = null,
        savedPrivate: PrivateData = PrivateData(),
    ): DebugWorld {
        resetTables()
        val read = Shared.reader
        Shared.reader = { path -> when (path) {
            "tables/device_only.json" -> fields
            "tables/collections.domain.json" -> """{"rentals":{"schema":"rental.schema.json"}}"""
            "schemas/rental.schema.json" -> """{"type":"object","properties":{"id":{"type":"string"}},"required":["id"]}"""
            else -> read(path)
        } }
        val store = MemoryStore(
            workspace = Workspace(domainRecords = savedRental?.let { mapOf(rentalKey to it) }.orEmpty()),
            privateData = savedPrivate,
        )
        val world = DebugWorld(backgroundScope, deviceStore = store, answers = listOf(FakeAnswer(MODEL_TEST, text = "A reply.")))
        world.core.start()
        Seed.workspace(world.core)
        world.core.answerEligibility(true, "US")
        world.core.setCloudHelp(true)
        world.core.whatGoesUp.presenter = { Decision.SEND }
        return world
    }

    private suspend fun DebugWorld.expectHeld(sent: Int, prompt: String = renterPrompt) {
        val leak = assertFailsWith<PersonalDataLeak> { core.whatGoesUp.ask(Payload(MODEL_TEST, prompt)) }
        assertEquals(listOf("value"), leak.findings)
        assertEquals(null, core.tryCloud(prompt))
        assertEquals(sent, engine.calls.size)
    }

    @Test fun holdsARenterSavedBeforeStartup() = runTest {
        start("""["renter"]""", rental).expectHeld(0)
    }

    @Test fun holdsARenterSavedAfterStartup() = runTest {
        val world = start("""["renter"]""")
        assertIs<TryOut.Answer>(world.core.tryCloud(renterPrompt))
        assertTrue(world.core.recordDomainChange(rentalKey, rental))
        world.expectHeld(1)
    }

    @Test fun sendsUnrelatedTextAndHoldsValuesFromDeviceOnlyArrays() = runTest {
        val names = buildJsonArray {
            add(JsonPrimitive("  Sample Renter  "))
            add(JsonPrimitive("Sample Renter"))
            add(JsonPrimitive(" R "))
            add(JsonPrimitive(""))
            add(JsonPrimitive(24))
        }
        val world = start("""["renter"]""", JsonObject(rental + ("renter" to names)))
        assertIs<TryOut.Answer>(world.core.tryCloud("R and 24 are examples."))
        world.expectHeld(1)
    }

    @Test fun sendsTheSameRenterWithAnEmptyDeviceOnlyTable() = runTest {
        val world = start("[]", rental)
        assertIs<TryOut.Answer>(world.core.tryCloud(renterPrompt))
        assertEquals(1, world.engine.calls.size)
        start("""["renter"]""", rental).expectHeld(0)
    }

    @Test fun holdsAPrivateNameSavedBeforeStartupWithAnEmptyDeviceOnlyTable() = runTest {
        start("[]", savedPrivate = savedBill).expectHeld(0, "Contact ada renter.")
    }

    @Test fun holdsANestedPrivateAccountNumberSavedAfterStartup() = runTest {
        val world = start("""["renter"]""")
        assertTrue(world.core.savePrivate { savedBill.copy(consent = it.consent) })
        world.expectHeld(0, "Check account 40021187.")
    }

    @Test fun sendsUnrelatedTextIncludingAOneCharacterValueAndNonStrings() = runTest {
        val world = start("[]", savedPrivate = savedBill)
        assertIs<TryOut.Answer>(world.core.tryCloud("Q and 24 are true examples."))
        assertEquals(1, world.engine.calls.size)
    }

    @Test fun sendsNormalWordsThatTheShellKeepsInItsOwnPrivateData() = runTest {
        val world = start("[]", savedPrivate = savedBill)
        assertTrue(world.core.savePrivate { it.copy(
            prefs = Prefs(deviceId = "device", privateDevice = "unknown"),
            consent = (it.consent ?: Consent()).copy(textFeatures = listOf("model_test")),
            payloads = it.payloads + PayloadLogRec(
                id = "p1", feature = "model_test", modelName = "gemini-3.5-flash-lite", bytes = 10, at = "2026-11-23T00:00:00Z",
            ),
        ) })
        val prompt = "Tell us: is this device unknown? Speak up about model_test."
        assertEquals(emptyList(), world.core.whatGoesUp.deny.findings(Payload(MODEL_TEST, prompt)))
        assertIs<TryOut.Answer>(world.core.tryCloud(prompt))
        assertEquals(1, world.engine.calls.size)
        world.expectHeld(1, "Contact ada renter.")
    }

    @Test fun sendsRecordIdsThatAnAppKeepsInItsPrivateRecords() = runTest {
        val uuid = "4f9c2b1e-8d3a-4c6f-9b2e-7a1d5c3e8f60"
        val kitId = "01JD3K8Q4R7T2V9W5X6Y8Z0A1B"
        val world = start("[]", savedPrivate = savedBill)
        assertTrue(world.core.savePrivate { it.copy(records = it.records + ("cut-status/bill-test" to buildJsonArray {
            add(JsonPrimitive(uuid)); add(JsonPrimitive(kitId))
        })) })
        assertIs<TryOut.Answer>(world.core.tryCloud("Things $uuid and $kitId were cut."))
        assertEquals(1, world.engine.calls.size)
        world.expectHeld(1, "Contact ada renter.")
    }

    @Test fun sendsShortWordsAndSchemaEnumWordsThatAnAppKeepsInItsPrivateRecords() = runTest {
        val world = start("[]", savedPrivate = savedBill)
        assertTrue(world.core.savePrivate { it.copy(records = it.records + ("card-source/test" to buildJsonObject {
            put("source", "device")
            put("other", buildJsonArray { add(JsonPrimitive("cloud")); add(JsonPrimitive("us")); add(JsonPrimitive("yes")) })
        })) })
        assertIs<TryOut.Answer>(world.core.tryCloud("Is the device or the cloud ok with us? yes."))
        assertEquals(1, world.engine.calls.size)
        world.expectHeld(1, "Contact ada renter.")
        world.expectHeld(1, "Check account 40021187.")
    }
}
