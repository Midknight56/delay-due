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

    @After fun resetTables() {
        TestShared.install()
        Shared.clear()
    }

    private suspend fun TestScope.start(fields: String, savedRental: JsonObject? = null): DebugWorld {
        resetTables()
        val read = Shared.reader
        Shared.reader = { path -> when (path) {
            "tables/device_only.json" -> fields
            "tables/collections.domain.json" -> """{"rentals":{"schema":"rental.schema.json"}}"""
            "schemas/rental.schema.json" -> """{"type":"object","properties":{"id":{"type":"string"}},"required":["id"]}"""
            else -> read(path)
        } }
        val store = MemoryStore(workspace = Workspace(domainRecords = savedRental?.let { mapOf(rentalKey to it) }.orEmpty()))
        val world = DebugWorld(backgroundScope, deviceStore = store, answers = listOf(FakeAnswer(MODEL_TEST, text = "A reply.")))
        world.core.start()
        Seed.workspace(world.core)
        world.core.answerEligibility(true, "US")
        world.core.setCloudHelp(true)
        world.core.whatGoesUp.presenter = { Decision.SEND }
        return world
    }

    private suspend fun DebugWorld.expectHeld(sent: Int) {
        val leak = assertFailsWith<PersonalDataLeak> { core.whatGoesUp.ask(Payload(MODEL_TEST, renterPrompt)) }
        assertEquals(listOf("value"), leak.findings)
        assertEquals(null, core.tryCloud(renterPrompt))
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
}
