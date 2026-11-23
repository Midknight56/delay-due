package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.base.SignInState
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class DomainSyncTest {
    private val thingKey = "things/abc_123"
    private val billKey = "bills/bill-1"
    private val revisionKey = "$thingKey/revisions/rev-1"
    private val thing = row("abc_123", "Fan")
    private val bill = JsonObject(row("bill-1", "May") + ("split" to JsonPrimitive(3)))
    private val revision = row("rev-1", "Before")

    @BeforeTest fun setup() {
        TestShared.install()
        val read = Shared.reader
        Shared.clear()
        Shared.reader = { path -> when (path) {
            "tables/collections.domain.json" -> """{
                "things":{"schema":"sync-thing.schema.json"},
                "bills":{"schema":"sync-bill.schema.json","derived":["split"]},
                "revisions":{"schema":"sync-thing.schema.json","parent":["things"]}
            }"""
            "tables/device_only.json" -> """["photo_local_id"]"""
            "schemas/sync-thing.schema.json" -> """{"type":"object","additionalProperties":false,
                "properties":{"id":{"type":"string"},"name":{"type":"string"}},"required":["id","name"]}"""
            "schemas/sync-bill.schema.json" -> """{"type":"object","additionalProperties":false,
                "properties":{"id":{"type":"string"},"name":{"type":"string"},"split":{"type":["integer","null"]}},
                "required":["id","name","split"]}"""
            else -> read(path)
        } }
    }

    @AfterTest fun cleanup() {
        TestShared.install()
        Shared.clear()
    }

    private fun row(id: String, name: String) = buildJsonObject {
        put("id", id)
        put("name", name)
    }

    private suspend fun TestScope.world(hook: DerivedFields? = null) = DebugWorld(backgroundScope, signedIn = true, derivedFields = hook).also {
        it.core.start()
        Seed.workspace(it.core)
        it.core.syncNow()
    }

    private fun DebugWorld.root(uid: String = "uid-test") = "users/$uid/workspaces/${core.workspace.value.record!!.id}"

    private fun Core.rows() = workspace.value.domainRecords

    private suspend fun TestScope.syncedRecords() = world().also { w ->
        assertTrue(w.core.recordDomainChange(thingKey, thing))
        assertTrue(w.core.recordDomainChange(revisionKey, revision))
        assertTrue(w.core.recordDomainChange(billKey, bill))
        w.core.syncNow()
        assertTrue(w.core.workspace.value.unsynced.isEmpty())
        assertEquals(setOf(thingKey, revisionKey, billKey), w.core.rows().keys)
    }

    @Test fun freshMemoryAccountKeepsThreeSyncedRecordsOnRestart() = runTest {
        val w = syncedRecords()
        val restarted = DebugWorld(backgroundScope, signedIn = true, deviceStore = w.store).core
        restarted.syncNow()
        assertEquals(w.core.rows(), restarted.rows())
    }

    @Test fun populatedMemoryAccountStillReportsRemoteDeletes() = runTest {
        val w = syncedRecords()
        val root = w.root()
        for (key in listOf(revisionKey, thingKey, billKey)) w.account.written.remove("$root/$key")
        w.core.syncNow()
        assertTrue(w.core.rows().isEmpty())
    }

    @Test fun failedServerReadKeepsEveryRecordAndPendingChange() = runTest {
        val w = syncedRecords()
        w.account.acceptWrites = false
        assertTrue(w.core.recordDomainChange(billKey, JsonObject(bill + ("name" to JsonPrimitive("Pending edit")))))
        val saved = w.store.workspace
        assertEquals(setOf(billKey), saved.unsynced)
        val offline = object : LocalOnlyAccount(SignInState.SignedIn("uid-test", null)) {
            override suspend fun listIds(collection: String): List<String> = error("server unavailable")
        }
        val restarted = DebugWorld(backgroundScope, deviceStore = w.store, account = offline).core
        val error = assertFailsWith<IllegalStateException> { restarted.syncNow() }
        assertEquals("server unavailable", error.message)
        assertEquals(saved, restarted.workspace.value)
        assertEquals(saved, w.store.workspace)
    }

    @Test fun journalsPushesAndReadsAThingAndNestedRevision() = runTest {
        val w = world()
        val root = w.root()
        assertTrue(w.core.recordDomainChange(thingKey, thing))
        assertTrue(w.core.recordDomainChange(revisionKey, revision))
        assertEquals(thing, w.core.rows()[thingKey])
        w.core.syncNow()
        assertEquals(thing, w.account.read("$root/$thingKey"))
        assertEquals(revision, w.account.read("$root/$revisionKey"))
        w.account.written.toMap().forEach { (path, data) ->
            if (path.startsWith("users/uid-test/")) w.account.writtenForOtherOwner(path, data)
        }
        assertTrue(w.core.useAccountWorkspace(Any()))
        assertEquals(mapOf(thingKey to thing, revisionKey to revision), w.core.rows())
    }

    private fun LocalOnlyAccount.writtenForOtherOwner(path: String, data: JsonObject) {
        written[path.replace("users/uid-test/", "users/uid-other/")] = data
    }

    @Test fun refusesInvalidAppPathsAndBodies() = runTest {
        val w = world()
        val root = w.root()
        for ((key, data) in listOf(
            "$revisionKey/x/deeper" to revision, "unknown/abc_123" to thing, "Things/abc_123" to thing,
            "jobs/abc_123/revisions/rev-1" to revision, "$billKey/revisions/rev-1" to revision,
            thingKey to row("another", "Fan"),
        )) {
            assertFalse(w.core.recordDomainChange(key, data), key)
            assertFalse(w.account.write("$root/$key", data), key)
        }
    }

    @Test fun sendsNullSplitAndRefusesACloudSplitValue() = runTest {
        val w = world()
        val root = w.root()
        assertTrue(w.core.recordDomainChange(billKey, bill))
        w.core.syncNow()
        assertEquals(JsonNull, w.account.written["$root/$billKey"]?.get("split"))
        w.account.written["$root/$billKey"] = bill
        assertNull(w.account.readTree("uid-test"))
    }

    @Test fun keepsDeviceOnlyFieldsLocalAndRejectsThemInCloudBodies() = runTest {
        val w = world()
        val root = w.root()
        val local = JsonObject(thing + ("photo_local_id" to JsonPrimitive("private")))
        assertTrue(w.core.recordDomainChange(thingKey, local))
        w.core.syncNow()
        assertEquals(local, w.core.rows()[thingKey])
        assertEquals(thing, w.account.written["$root/$thingKey"])
        w.account.written["$root/$thingKey"] = local
        assertNull(w.account.readTree("uid-test"))
    }

    @Test fun deletesAllAppRowsBeforeTheirParents() = runTest {
        val w = world()
        val root = w.root()
        w.account.written["$root/$thingKey"] = thing
        w.account.written["$root/$revisionKey"] = revision
        w.account.written["$root/$billKey"] = JsonObject(bill + ("split" to JsonNull))
        assertTrue(w.core.deleteMyData(cloud = true))
        assertTrue(w.account.written.keys.none { it.startsWith(root) })
        val paths = w.account.log.filter { it.op == "delete" }.map { it.path }
        assertTrue(paths.indexOf("$root/$revisionKey") in 0 until paths.indexOf("$root/$thingKey"))
        assertTrue(w.core.rows().isEmpty())
    }

    @Test fun accountSwitchLoadsTheNewTreeAndKeepsTheOldDomainJournalPrivate() = runTest {
        val calls = mutableListOf<String>()
        val w = world { key, record, _ ->
            calls += key
            JsonObject(record + ("split" to JsonPrimitive(9)))
        }
        val root = w.root()
        assertTrue(w.core.recordDomainChange(thingKey, thing))
        w.core.syncNow()
        w.account.writtenForOtherOwner(root, w.account.written.getValue(root))
        w.account.writtenForOtherOwner("$root/$billKey", JsonObject(bill + ("split" to JsonNull)))
        assertTrue(w.core.useAccountWorkspace(Any()))
        assertEquals(setOf(billKey), w.core.rows().keys)
        assertEquals(JsonPrimitive(9), w.core.rows()[billKey]?.get("split"))
        assertEquals(listOf(billKey), calls)
        w.core.signOutAccount()
        w.account.signInAs("uid-test")
        w.core.syncNow()
        assertEquals(thing, w.core.rows()[thingKey])
        assertNull(w.core.rows()[billKey])
    }
}
