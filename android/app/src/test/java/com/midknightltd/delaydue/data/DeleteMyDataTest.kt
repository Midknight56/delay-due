package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.BeforeTest
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class DeleteMyDataTest {
    @BeforeTest fun setUp() = TestShared.install()

    private suspend fun TestScope.synced(): DebugWorld {
        val w = DebugWorld(backgroundScope, signedIn = true)
        w.core.start()
        Seed.workspace(w.core, "Example workspace")
        w.core.syncNow()
        assertTrue(w.account.written.keys.any { "/workspaces/" in it }, "the account holds a workspace before the delete")
        w.account.written["users/uid-test/workspaces/${w.core.workspace.value.record!!.id}/jobs/example"] = kotlinx.serialization.json.JsonObject(emptyMap())
        return w
    }

    @Test fun aRefusedMarkerGetsAFreshSessionAndOneMoreTry() = runTest {
        val w = synced()
        w.account.staleSession = true
        assertTrue(w.core.deleteMyData(cloud = true), "the delete heals in the same app run, with no restart")
        assertEquals(1, w.account.refreshes, "one fresh session, then the marker again")
        assertTrue(w.account.userDeleted)
        assertNull(w.core.workspace.value.record)
    }

    @Test fun theCloudCopyGoesInWebsOrderThenTheSignInThenThePhone() = runTest {
        val w = synced()
        val before = w.account.log.size
        assertTrue(w.core.deleteMyData(cloud = true))
        assertEquals(setOf("users/uid-test/deletion/marker"), w.account.written.keys.filter { it.startsWith("users/uid-test/") }.toSet(), "only the marker is left in the account")
        assertTrue(w.account.userDeleted, "the sign in is deleted")
        assertNull(w.core.workspace.value.record, "the phone copy is cleared")
        val kinds = w.account.log.drop(before).filter { it.op == "delete" }.map { it.path.split('/').let { p -> if (p.size == 4) "workspace" else p[4] } }
        assertEquals(listOf("jobs", "workspace"), kinds.distinct(), "jobs go before their workspace")
    }

    @Test fun theMarkerIsTheFirstWriteOnceAndAfterItNoRecordCanBeWrittenBack() = runTest {
        val w = synced()
        val before = w.account.log.size
        w.account.refuseUserDelete = true
        assertFalse(w.core.deleteMyData(cloud = true), "the sign in delete is refused")
        val steps = w.account.log.drop(before)
        assertEquals("set users/uid-test/deletion/marker", steps.first().let { "${it.op} ${it.path}" }, "the marker goes first")
        // Another phone of the same account writes its workspace back: the rules refuse it after the marker.
        assertFalse(w.account.write("users/uid-test/workspaces/${w.core.workspace.value.record!!.id}", kotlinx.serialization.json.JsonObject(emptyMap())))
        w.account.refuseUserDelete = false
        val again = w.account.log.size
        assertTrue(w.core.deleteMyData(cloud = true))
        assertTrue(w.account.log.drop(again).none { it.path.endsWith("/deletion/marker") }, "the marker is made once")
        assertTrue(w.account.userDeleted)
    }

    @Test fun aFailedStepKeepsTheSignInAndThePhoneCopy() = runTest {
        val w = synced()
        w.account.acceptWrites = false
        assertFalse(w.core.deleteMyData(cloud = true))
        assertFalse(w.account.userDeleted)
        assertNotNull(w.core.workspace.value.record, "the phone copy stays, so Try again can finish the job")
    }

    @Test fun withNoSignalTheCloudDeleteDoesNotStart() = runTest {
        val w = DebugWorld(backgroundScope, signedIn = true, online = false)
        w.core.start()
        Seed.workspace(w.core, "Example workspace")
        assertFalse(w.core.deleteMyData(cloud = true))
        assertNotNull(w.core.workspace.value.record)
        assertTrue(w.core.deleteMyData(cloud = false), "Delete local copy works with no signal")
        assertNull(w.core.workspace.value.record)
    }
}
