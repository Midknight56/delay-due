package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.queue.HandlerResult
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class WorkspaceSavesTest {
    @get:Rule val temp = TemporaryFolder()
    private val usd = JsonPrimitive("USD")
    private val cad = JsonPrimitive("CAD")
    private val sample = JsonObject(mapOf("currency" to usd))

    @Before fun setUp() {
        TestShared.install()
        val readShell = Shared.reader
        Shared.reader = { path -> when (path) {
            "schemas/workspace_fields.schema.json" -> """{
                "${'$'}schema":"https://json-schema.org/draft/2020-12/schema",
                "${'$'}id":"workspace_fields.schema.json",
                "type":"object","properties":{"currency":{"type":"string"}},
                "required":["currency"],"additionalProperties":false
            }"""
            "fixtures/workspace_fields.sample.json" -> sample.toString()
            else -> readShell(path)
        } }
        Shared.clear()
    }

    @After fun tearDown() {
        TestShared.install()
        Shared.clear()
    }

    private fun TestScope.world(online: Boolean = false, signedIn: Boolean = false) =
        DebugWorld(backgroundScope, online = online, signedIn = signedIn, deviceStore = FileStore(temp.newFolder()))

    // Seed the existing save paths independently of the create API under test.
    private fun Core.seed(fields: JsonObject = Shared.json("fixtures/workspace_fields.sample.json")) {
        val stamp = now()
        val record = WorkspaceRecord(newId(), name = "Local hours", createdAt = stamp, updatedAt = stamp, domainFields = fields)
        assertTrue(save({ it.copy(record = record) }, "workspace"))
    }

    private fun Core.payload() = assertIs<Core.CloudRecord.Ok>(cloudRecord("uid-test", "workspace"))

    private fun Core.expectStoredAndSendable(name: String, currency: JsonPrimitive = usd) {
        val saved = assertNotNull(env.store.loadWorkspace().record)
        assertEquals(name, saved.name)
        assertEquals(currency, saved.domainFields["currency"])
        val payload = assertIs<Core.CloudRecord.Ok>(cloudRecord("uid-test", "workspace", Workspace(record = saved)))
        assertEquals(JsonPrimitive(name), payload.data["name"])
        assertEquals(currency, payload.data["currency"])
    }

    @Test fun refusesMissingCurrencyInWorkspaceCheckAndSyncPayload() = runTest {
        val w = world()
        w.core.seed(JsonObject(emptyMap()))
        val saved = assertNotNull(w.env.store.loadWorkspace().record)
        val raw = StoreJson.encodeToJsonElement(WorkspaceRecord.serializer(), saved).jsonObject
        assertNull(decodeWorkspaceRecord(raw))
        val rejected = assertIs<Core.CloudRecord.Bad>(w.core.cloudRecord("uid-test", "workspace"))
        assertTrue(rejected.problems.any { "currency" in it }, rejected.problems.toString())
    }

    @Test fun keepsCurrencyOnRenameAndSyncPush() = runTest {
        val w = world(online = true, signedIn = true)
        w.core.seed()
        assertTrue(w.core.renameWorkspace("Renamed hours"))
        w.core.expectStoredAndSendable("Renamed hours")
        w.core.syncNow()
        assertEquals(w.core.payload().data, w.account.written[w.core.payload().path])
        assertTrue(w.core.workspace.value.unsynced.isEmpty())
        w.core.expectStoredAndSendable("Renamed hours")
    }

    @Test fun keepsCurrencyWhenJobFinishes() = runTest {
        val w = world()
        w.core.seed()
        w.core.queue.register("task") { _, _ ->
            assertTrue(w.core.save({ current -> current.copy(record = current.record?.copy(updatedAt = w.core.now())) }, "workspace"))
            HandlerResult.Done("finished")
        }
        w.core.queue.enqueue("task", payload = "work", approved = true)
        assertEquals(1, w.core.queue.runDue(online = true))
        assertEquals(JobStatus.DONE, w.env.jobStore.all().single().status)
        w.core.expectStoredAndSendable("Local hours")
    }

    @Test fun keepsRemoteCurrencyWhenAccountWorkspaceIsPulled() = runTest {
        val w = world(online = true, signedIn = true)
        w.core.seed()
        w.core.syncNow()
        val remote = JsonObject(w.core.payload().data + mapOf(
            "id" to JsonPrimitive(w.core.newId()), "name" to JsonPrimitive("Remote hours"), "currency" to cad,
        ))
        w.account.written["users/uid-other/workspaces/${remote.getValue("id").jsonPrimitive.content}"] = remote
        assertTrue(w.core.useAccountWorkspace(Unit))
        w.core.expectStoredAndSendable("Remote hours", cad)
    }

    @Test fun keepsCurrencyWhenSavedCopyIsRestoredAndOpened() = runTest {
        val w = world()
        w.core.seed()
        val copy = w.core.copyArchive()
        assertTrue(w.core.renameWorkspace("New hours"))
        val restored = assertIs<RestoreOut.Ready>(w.core.restoreCopy(copy.size.toLong()) { copy.inputStream() })
        assertTrue(w.core.openOlderWorkspace(restored.name))
        w.core.expectStoredAndSendable("Local hours")
    }

    @Test fun keepsCurrencyWhenAnOwnerSwitchSavesTheOlderWorkspaceAndItIsReopened() = runTest {
        val w = world(online = true, signedIn = true)
        w.core.seed()
        w.core.syncNow()
        w.core.signOutAccount()
        w.account.signInAs("uid-other")
        w.core.syncNow()
        assertNull(w.env.store.loadWorkspace().record)
        w.core.signOutAccount()
        w.account.signInAs("uid-test")
        w.core.syncNow()
        w.core.expectStoredAndSendable("Local hours")
    }

    private suspend fun DebugWorld.conflict(): String {
        core.seed()
        core.syncNow()
        val (path, local) = core.payload()
        account.written[path] = JsonObject(local + mapOf(
            "name" to JsonPrimitive("Account hours"), "currency" to cad,
            "revision" to JsonPrimitive(local.getValue("revision").jsonPrimitive.int + 1),
        ))
        assertTrue(core.renameWorkspace("Phone hours"))
        core.syncNow()
        assertEquals(setOf("workspace"), core.conflicts.value)
        return path
    }

    @Test fun keepsPhoneCurrencyWhenThisPhoneWinsTheConflict() = runTest {
        val w = world(online = true, signedIn = true)
        val path = w.conflict()
        w.core.keepMine("workspace")
        w.core.syncNow()
        assertEquals(emptySet(), w.core.conflicts.value)
        assertEquals(usd, w.account.written[path]?.get("currency"))
        w.core.expectStoredAndSendable("Phone hours")
    }

    @Test fun keepsAccountCurrencyWhenTheAccountWinsTheConflict() = runTest {
        val w = world(online = true, signedIn = true)
        w.conflict()
        w.core.takeCloud("workspace")
        assertEquals(emptySet(), w.core.conflicts.value)
        w.core.expectStoredAndSendable("Account hours", cad)
    }

    @Test fun createStoresCurrency() = runTest {
        val w = world()
        assertTrue(w.core.createWorkspace("New hours", sample))
        w.core.expectStoredAndSendable("New hours")
    }

    @Test fun createRefusesAShellFieldInAppFields() = runTest {
        val w = DebugWorld(backgroundScope, online = false)
        assertFalse(w.core.createWorkspace("New hours", JsonObject(sample + ("name" to JsonPrimitive("Override")))))
        assertNull(w.store.loadWorkspace().record)
        assertNull(w.core.workspace.value.record)
    }
}
