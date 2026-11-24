package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Test
import java.util.UUID
import kotlin.random.Random
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class SendScanTest {
    @Test fun tenThousandSeededUuidsPass() = runTest {
        TestShared.install()
        val deny = DebugWorld(backgroundScope).core.whatGoesUp.deny
        val random = Random(0x29ab47e1)
        val held = (1..10_000).count {
            val most = (random.nextLong() and 0xf000L.inv()) or 0x4000L
            val least = (random.nextLong() and (Long.MAX_VALUE shr 1)) or Long.MIN_VALUE
            "phone" in deny.findings(Payload("test", "Part ${UUID(most, least)} is missing."))
        }
        assertEquals(0, held)
    }

    @Test fun tenThousandSeededKitIdsPass() = runTest {
        TestShared.install()
        val deny = DebugWorld(backgroundScope).core.whatGoesUp.deny
        val random = Random(0x29ab47e1)
        val alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
        val held = (1..10_000).count {
            val id = buildString(26) {
                append(alphabet[random.nextInt(8)])
                repeat(25) { append(alphabet[random.nextInt(alphabet.length)]) }
            }
            "phone" in deny.findings(Payload("test", "Part $id is missing."))
        }
        assertEquals(0, held)
    }

    @Test fun coreDenyListMatchesTheSharedCases() = runTest {
        TestShared.install()
        val original = Shared.reader
        val fixtures = TestShared.cases(TestShared.fixture("logic/personal_scan.json"), "cases")
        var codes = "[]"
        Shared.reader = { path ->
            if (path == "tables/personal_codes.json") codes else original(path)
        }
        Shared.clear()
        try {
            for (fixture in fixtures) {
                codes = fixture.getValue("codes").toString()
                val deny = DebugWorld(backgroundScope).core.whatGoesUp.deny
                val text = fixture.getValue("text").jsonPrimitive.content
                deny.setValues(fixture.getValue("values").jsonArray.map { it.jsonPrimitive.content })
                val reason = fixture.getValue("reason").jsonPrimitive.contentOrNull
                val expected = if (reason == "code") fixture.getValue("name").jsonPrimitive.content else reason
                assertEquals(expected, deny.findings(Payload("test", text)).firstOrNull(), fixture.getValue("label").jsonPrimitive.content)
            }
        } finally {
            Shared.reader = original
            Shared.clear()
        }
    }

    @Test fun aMissingOrBrokenCodeTableStopsTheAppStart() = runTest {
        TestShared.install()
        val original = Shared.reader
        val tables = listOf<(String) -> String>(
            { path -> if (path == "tables/personal_codes.json") throw java.io.FileNotFoundException(path) else original(path) },
            { path -> if (path == "tables/personal_codes.json") "{ not json" else original(path) },
        )
        try {
            for (reader in tables) {
                Shared.reader = reader
                Shared.clear()
                val error = assertFailsWith<IllegalStateException> { DebugWorld(backgroundScope).core.whatGoesUp }
                assertTrue("personal_codes.json" in error.message.orEmpty(), error.message)
            }
        } finally {
            Shared.reader = original
            Shared.clear()
        }
    }

    @Test fun valuesAddedAfterStartupBlockPreviewAndQueuedSend() = runTest {
        TestShared.install()
        val preview = DebugWorld(backgroundScope).core.whatGoesUp
        val payload = Payload("test", "Owner Dana-Reyes")
        assertTrue(preview.deny.findings(payload).isEmpty())
        preview.deny.setValues(listOf("Dana Reyes"))
        assertEquals(listOf("value"), preview.deny.findings(payload))
        assertFailsWith<PersonalDataLeak> { preview.ask(payload) }
        assertFailsWith<PersonalDataLeak> { preview.recordSent(payload) }
        assertTrue(preview.log.entries().isEmpty())
        preview.deny.setValues(emptyList())
        assertTrue(preview.deny.findings(payload).isEmpty())
    }
}
