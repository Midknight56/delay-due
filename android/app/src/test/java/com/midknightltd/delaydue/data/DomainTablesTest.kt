package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.telemetry.TelemetryRefused
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.S
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import org.junit.After
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class DomainTablesTest {
    private val workspace = Json.parseToJsonElement("""
        {
          "id": "00000000-0000-4000-8000-000000000001", "schema_version": 1,
          "name": "Hours", "revision": 1,
          "created_at": "2026-11-17T20:00:00.000Z", "updated_at": "2026-11-17T20:00:00.000Z",
          "rate": 25, "currency": "USD", "period_kind": "weekly", "period_anchor": "2026-11-16",
          "week_start": 1, "ot_rule": { "kind": "none" }, "rounding_min": 5
        }
    """.trimIndent()).jsonObject

    @Before fun setUp() {
        TestShared.install()
        val shellReader = Shared.reader
        Shared.reader = { path ->
            javaClass.getResourceAsStream("/domain-sample/$path")
                ?.bufferedReader()?.use { it.readText() } ?: shellReader(path)
        }
        Shared.clear()
    }

    @After fun tearDown() {
        TestShared.install()
        Shared.clear()
    }

    @Test fun findsAppAndShellStrings() {
        assertEquals("Set up your hours", S("s02.title"))
        assertEquals(Shared.json("tables/strings.en.json")["home.title"], JsonPrimitive(S("home.title")))
    }

    @Test fun allowsAppAndShellEvents() = runTest {
        val telemetry = DebugWorld(backgroundScope, online = false).core.telemetry
        assertTrue(telemetry.log("hours_setup", mapOf("period_kind" to "weekly", "rule_kind" to "none")))
        assertTrue(telemetry.log("save_copy_start"))
    }

    @Test fun allowsRegisteredFeaturesAndTheModelCheck() = runTest {
        val core = DebugWorld(backgroundScope, online = false).core
        core.router.register(core.router.feature(MODEL_TEST).copy(id = "f7_cuts"))
        val telemetry = core.telemetry
        assertTrue(telemetry.log("wait_cloud_shown", mapOf("feature" to "f7_cuts")))
        assertTrue(telemetry.log("wait_cloud_shown", mapOf("feature" to MODEL_TEST)))
        assertEquals(listOf("f7_cuts", MODEL_TEST), telemetry.events.value.map { it.params["feature"] })
    }

    @Test fun allowsFeaturesRegisteredAfterTheFirstEvent() = runTest {
        val core = DebugWorld(backgroundScope, online = false).core
        val telemetry = core.telemetry
        assertTrue(telemetry.log("wait_cloud_shown", mapOf("feature" to MODEL_TEST)))
        val params = mapOf("feature" to "late_feature")
        assertFailsWith<TelemetryRefused> { telemetry.log("wait_cloud_shown", params) }
        core.router.register(core.router.feature(MODEL_TEST).copy(id = "late_feature"))
        assertTrue(telemetry.log("wait_cloud_shown", params))
    }

    @Test fun refusesUnregisteredFeaturesInStrictAndReleaseBuilds() = runTest {
        val params = mapOf("feature" to "f9_none")
        val strict = DebugWorld(backgroundScope, online = false).core.telemetry
        assertFailsWith<TelemetryRefused> { strict.log("wait_cloud_shown", params) }
        val release = DebugWorld(backgroundScope, online = false, strictEvents = false).core.telemetry
        assertFalse(release.log("wait_cloud_shown", params))
        assertEquals(1, release.refused)
        assertTrue(release.events.value.isEmpty())
    }

    @Test fun checksAndKeepsWorkspaceFields() = runTest {
        assertEquals(workspace, assertIs<CloudShape.Result.Ok>(CloudShape.shape("workspace", workspace)).data)
        assertIs<CloudShape.Result.Bad>(CloudShape.shape("workspace", JsonObject(workspace + ("unexpected" to JsonPrimitive(true)))))
        assertIs<CloudShape.Result.Bad>(CloudShape.shape("workspace", JsonObject(workspace - "rate")))
        assertIs<CloudShape.Result.Bad>(CloudShape.shape("workspace", JsonObject(workspace + ("rounding_min" to JsonPrimitive(7)))))

        val record = assertNotNull(decodeWorkspaceRecord(workspace))
        val saved = StoreJson.encodeToString(Workspace.serializer(), Workspace(record = record))
        val restored = StoreJson.decodeFromString(Workspace.serializer(), saved)
        val core = DebugWorld(backgroundScope, online = false).core
        assertTrue(core.replaceWorkspace(restored))
        assertEquals(workspace, assertIs<Core.CloudRecord.Ok>(core.cloudRecord("uid", "workspace")).data)
    }

    @Test fun rejectsDuplicateStringKeys() {
        replaceSharedFile("tables/strings.domain.en.json", """{"home.title":"Duplicate"}""")
        assertTrue(assertFailsWith<IllegalArgumentException> { S("home.title") }.message.orEmpty().contains("home.title"))
    }

    @Test fun rejectsDuplicateEventNames() = runTest {
        replaceSharedFile("tables/events.domain.json", """{"save_copy_start":{}}""")
        val error = assertFailsWith<IllegalArgumentException> { DebugWorld(backgroundScope, online = false).core }
        assertTrue(error.message.orEmpty().contains("save_copy_start"))
    }

    @Test fun rejectsDuplicateWorkspaceFields() {
        replaceSharedFile("schemas/workspace_fields.schema.json", """{"properties":{"name":{"type":"string"}}}""")
        val error = assertFailsWith<IllegalArgumentException> { CloudShape.shape("workspace", workspace) }
        assertTrue(error.message.orEmpty().contains("name"))
    }

    private fun replaceSharedFile(name: String, content: String) {
        val previous = Shared.reader
        Shared.reader = { path -> if (path == name) content else previous(path) }
        Shared.clear()
    }
}
