package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonPrimitive
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class ConflictTest {
    @BeforeTest fun setUp() = TestShared.install()

    private class Setup(val w: DebugWorld, val key: String, val path: String)

    private suspend fun TestScope.twoEdits(block: suspend (Setup) -> Unit) {
        val scope = CoroutineScope(coroutineContext + SupervisorJob())
        val w = DebugWorld(scope, online = true, signedIn = true)
        try {
            w.core.start()
            Seed.workspace(w.core, "Example workspace")
            w.core.syncNow()
            val path = w.account.written.keys.single { "/workspaces/" in it }
            val synced = w.account.written.getValue(path)
            val rev = synced.getValue("revision").jsonPrimitive.int
            w.account.written[path] = JsonObject(synced + mapOf("name" to JsonPrimitive("Workspace in account"), "revision" to JsonPrimitive(rev + 1), "updated_at" to JsonPrimitive("2026-11-18T10:00:00.000Z")))
            assertTrue(w.core.renameWorkspace("Workspace on this phone"))
            w.core.syncNow()
            block(Setup(w, "workspace", path))
        } finally { scope.cancel() }
    }

    private fun name(o: JsonObject?) = o?.get("name")?.jsonPrimitive?.content

    @Test fun r27BothVersionsAreKeptAndTheConflictIsShown() = runTest {
        twoEdits { s ->
            assertEquals(setOf(s.key), s.w.core.conflicts.value, "the change is a conflict, not a silent wait")
            assertEquals("Workspace in account", name(s.w.account.written[s.path]), "the account keeps the other phone's edit")
            assertEquals("Workspace on this phone", s.w.core.workspace.value.record?.name, "this phone keeps its edit")
        }
    }

    @Test fun r27UseThisVersionSendsThisPhonesEditOverTheAccountOne() = runTest {
        twoEdits { s ->
            val cloudRev = s.w.account.written.getValue(s.path).getValue("revision").jsonPrimitive.int
            s.w.core.keepMine(s.key)
            s.w.core.syncNow()
            assertEquals("Workspace on this phone", name(s.w.account.written[s.path]))
            assertEquals(cloudRev + 1, s.w.account.written.getValue(s.path).getValue("revision").jsonPrimitive.int)
            assertEquals(emptySet(), s.w.core.conflicts.value)
            assertTrue(s.key !in s.w.core.workspace.value.unsynced, "nothing waits")
        }
    }

    @Test fun r27UseAccountVersionReplacesThisPhonesEdit() = runTest {
        twoEdits { s ->
            s.w.core.takeCloud(s.key)
            assertEquals("Workspace in account", s.w.core.workspace.value.record?.name)
            assertEquals(emptySet(), s.w.core.conflicts.value)
            assertTrue(s.key !in s.w.core.workspace.value.unsynced, "nothing waits")
            assertEquals("Workspace in account", name(s.w.account.written[s.path]), "the account is unchanged")
        }
    }
}
