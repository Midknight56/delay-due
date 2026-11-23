package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.TestShared
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import java.io.File

/** Replays the shared booking code cases through the notice scrub both readers get. */
class BookingCodesTest {
    @Before fun setup() = TestShared.install()

    private fun golden() = generateSequence(File("").absoluteFile) { it.parentFile }
        .map { File(it, "shared/fixtures/logic/booking_codes.json") }.first { it.isFile }

    @Test fun everyGoldenLineMatchesTheBookingCodeRule() {
        val cases = Json.parseToJsonElement(golden().readText()).jsonObject.getValue("cases").jsonArray
        for (case in cases) {
            val line = case.jsonObject.getValue("line").jsonPrimitive.content
            val expected = case.jsonObject.getValue("removed").jsonPrimitive.boolean
            assertEquals(line, expected, scrubNotice(line, JsonObject(emptyMap())).isEmpty())
        }
    }
}
