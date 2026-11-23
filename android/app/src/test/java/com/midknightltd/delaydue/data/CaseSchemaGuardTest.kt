package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.guard.SchemaGuard
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File

/** The case schema's if/then rules use "not" and "allOf" inside "if": a draft may hold blank flight fields, later states may not. */
class CaseSchemaGuardTest {
    @Before fun setup() = TestShared.install()

    private val guard by lazy { SchemaGuard { path -> Shared.text("schemas/$path") } }
    private val verdict by lazy {
        val file = generateSequence(File("").absoluteFile) { it.parentFile }
            .map { File(it, "shared/fixtures/logic/domain_records.json") }.first { it.isFile }
        Json.parseToJsonElement(file.readText()).jsonObject.getValue("cases").jsonObject
    }
    private fun with(vararg fields: Pair<String, kotlinx.serialization.json.JsonElement>) = JsonObject(verdict + fields)
    private fun ok(value: JsonObject) = guard.check("case.schema.json", value).ok

    @Test fun draftWithAllFourFlightFieldsBlankSaves() {
        assertTrue(ok(with("state" to JsonPrimitive("draft"), "flight_no" to JsonNull, "incident_date" to JsonNull,
            "sched_arrival" to JsonNull, "actual_arrival" to JsonNull)))
    }

    @Test fun verdictWithBlankFlightNumberIsRefused() {
        assertFalse(ok(with("flight_no" to JsonNull)))
    }

    @Test fun delayVerdictNeedsArrivalCancellationDoesNot() {
        assertFalse(ok(with("actual_arrival" to JsonNull)))
        assertTrue(ok(with("incident_type" to JsonPrimitive("cancellation"), "actual_arrival" to JsonNull)))
    }

    @Test fun fullVerdictSamplePasses() {
        assertTrue(ok(verdict))
    }
}
