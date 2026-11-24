package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.preview.Decision
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class CaseSendTest {
    private suspend fun TestScope.start(): DebugWorld {
        TestShared.install()
        val world = DebugWorld(backgroundScope, answers = listOf(FakeAnswer(MODEL_TEST, text = "A reply.")))
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.answerEligibility(true, "CA")
        core.setCloudHelp(true)
        assertTrue(core.cloudOpen())
        core.whatGoesUp.presenter = { Decision.SEND }

        val workspaceId = core.workspace.value.record!!.id
        val caseId = assertNotNull(core.createCase(workspaceId))
        val saved = assertNotNull(core.updateCase(workspaceId, caseId) { record ->
            JsonObject(record + mapOf(
                "booking_ref" to JsonPrimitive("QXBRTM"),
                "passenger_names" to JsonArray(listOf(JsonPrimitive("Ada Renter"))),
            ))
        })
        assertEquals(JsonPrimitive("QXBRTM"), saved["booking_ref"])
        assertEquals(JsonArray(listOf(JsonPrimitive("Ada Renter"))), saved["passenger_names"])
        return world
    }

    private suspend fun DebugWorld.expectHeld(prompt: String) {
        val answer = core.tryCloud(prompt)
        assertTrue(engine.calls.isEmpty(), "The model received the held text.")
        assertNull(answer)
    }

    @Test fun holdsASavedPassengerName() = runTest {
        start().expectHeld("Contact Ada Renter.")
    }

    @Test fun holdsALowercaseSavedBookingReference() = runTest {
        start().expectHeld("Check ref qxbrtm.")
    }

    @Test fun sendsTextWithoutEitherCaseValue() = runTest {
        val world = start()
        val answer = assertIs<TryOut.Answer>(world.core.tryCloud("The trip was delayed."))
        assertEquals(Side.CLOUD, answer.side)
        assertEquals(1, world.engine.calls.size)
    }
}
